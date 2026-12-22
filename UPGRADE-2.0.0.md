# Upgrading to 2.0.0

How to upgrade an existing release of the chart to 2.0.0, from a 1.x version or from a previous 2.0.0-Beta.N. This file
is updated with each beta, until the final version.

**Current version: 2.0.0-Beta.3.** This is a pre-release: test the upgrade on a copy of your instance first.

In the commands, `<fullname>` is `<release>-xwiki`, or the name of the release when it contains "xwiki".

## Before you upgrade

1. Back up the database and the volumes of XWiki and Solr.
2. From a version older than 1.8.0, upgrade to 1.8.0 first. During development we tested upgrades from 1.8.0 and
   2.0.0-Beta.2. From 2.0.0-Beta.1 we only tested the upgrade to 2.0.0-Beta.2.
3. Change your values according to this table:

   | You have | What to do | From |
   |---|---|---|
   | A cluster (`cluster.enabled=true`) | Set [`persistence.shared.existingClaim: xwiki`](#volumes-of-xwiki) | 1.x, Beta.1 |
   | `workloadStateful=false` | Set [`persistence.existingClaim: xwiki`](#volumes-of-xwiki) | 1.x, Beta.1 |
   | MariaDB without `image.tag` | Set the [version of XWiki](#mariadb-set-the-version-of-xwiki), to avoid a downgrade | 1.x |
   | Only `mariadb.enabled=true` or `postgresql.enabled=true` | Say [which database to use](#choice-of-the-database) | 1.x |
   | Values of the Bitnami charts (`mysql.primary.*`, etc.) | Replace them, see [Databases](#databases-deployed-by-the-chart) | 1.x |
   | Metrics of the database (`mysql.metrics.*`, etc.) | Replace them, see [Metrics](#metrics-of-the-database) | 1.x |
   | `solr.downloadCores` | Remove it, see [Solr](#solr) | 1.x |
   | XWiki older than 16.2.0 with the Solr of the chart | Set [`solr.image.tag`](#solr) | 1.x, Beta.1 |
   | `autoscaling.enabled=true` | Set it to `false`, with a fixed `cluster.replicas` | 1.x, Beta.1 |
   | An image that runs as a non-root user | Set [`securityContext.enabled: true`](#images-that-run-as-a-non-root-user) | 1.x, Beta.1 |
   | A `version` or `url` in `glowroot` or `prometheus.javaagent` | Set its `sha256` too, see [Java agents](#java-agents) | 1.x, Beta.1, Beta.2 |
   | Several of `customJavaAgent`, `glowroot` and `prometheus.javaagent` | Disable the ones you don't want, see [Java agents](#java-agents) | 1.x, Beta.1, Beta.2 |
   | `prometheus.javaagent.enabled=true` | Check your dashboards, see [Java agents](#java-agents) | 1.x, Beta.1, Beta.2 |
   | `prometheus.javaagent.enabled=true` and the PodMonitor of the chart | Set `prometheus.podmonitor.enabled: true`, see [Java agents](#java-agents) | 1.x, Beta.1, Beta.2 |

## Upgrade

```
helm upgrade <release> xwiki-helm/xwiki --version <version> -n <namespace> -f <your values> --timeout 30m
```

- Do not use `--reuse-values` from 1.x or a previous beta. It omits new defaults that the chart needs and can stop
  the upgrade with an error such as `nil pointer evaluating interface {}.enabled`. Pass your values file or use
  `--reset-then-reuse-values`.
- Expect a restart of the pods of XWiki and of the database deployed by the chart at each change of the version of the
  chart, even with the same values: their labels contain this version.
- Before the upgrade, a job migrates the data of the release: database, volumes of the XWiki nodes, Solr. Helm waits for
  it, 5 minutes by default: use a higher `--timeout` with a lot of data.
- XWiki is stopped during the migration of a cluster.
- The job first checks the values: when one is missing, the upgrade stops with a message and nothing is changed. See
  [The upgrade is stopped](#the-upgrade-is-stopped).
- `migrations.enabled=false` also disables these checks.

## Details

### Databases deployed by the chart

*From 1.x.* The databases now use the official images (`mysql`, `mariadb`, `postgres`) instead of the Bitnami charts.
The data is migrated during the upgrade, in the same volume. Downgrading a database is not supported.

The values `enabled`, `auth.username`, `auth.password`, `auth.rootPassword` (MySQL and MariaDB), `auth.database` and
`initdbScripts` are still used. Most other values of the Bitnami charts are ignored. In particular:

- `<database>.image`: remove it if you set a Bitnami image;
- `<database>.primary.*`: see `persistence`, `resources` and `args` of each database in
  [values.yaml](charts/xwiki/values.yaml). `primary.podAnnotations`, `primary.extraEnvVars`, `primary.extraVolumes`,
  `primary.extraVolumeMounts` and `primary.sidecars` are now `<database>.podAnnotations`, etc.

A Bitnami database with replicas was not tested.

### Metrics of the database

*From 1.x.* The `<database>.metrics.*` values of the Bitnami charts are ignored: the exporter of the database
(`mysqld_exporter` or `postgres_exporter`), its Service and its ServiceMonitor are no longer created, and their metrics
stop after the upgrade. To keep metrics of the database, either:

- read them with an OpenTelemetry Collector (not deployed by the chart) and its `mysql` or `postgresql` receiver,
  through the Service of the database (`<release>-<database>`), with a monitoring user;
- or run the exporter yourself next to the database with `<database>.sidecars`, and create its Service and
  ServiceMonitor.

To create the monitoring user:

1. Create the Secret of its password. This command generates the password without showing it, and without leaving it in
   the history of the shell or in the arguments of a process:

   ```
   openssl rand -hex 24 | tr -d '\n' | kubectl -n <namespace> create secret generic database-monitoring \
     --from-file=password=/dev/stdin
   ```

2. Add the `extraEnvVars` and the script `10-monitoring.sh` of the example of your database in
   [values.yaml](charts/xwiki/values.yaml) to your values. The script reads the password from the environment of the
   container: never write the password in the script, which is stored in a ConfigMap.
3. Install or upgrade the release. An upgrade restarts the database.
4. A new database runs the script when it is created. For an existing database, run **only the matching command**
   below, once, after the database is ready. Don't paste the SQL into a client: it may use the variable name as the
   password. Changing the Secret later does not change the password in the database.

   ```
   # MySQL
   kubectl -n <namespace> exec <release>-mysql-0 -c mysql -- bash /docker-entrypoint-initdb.d/10-monitoring.sh
   # MariaDB
   kubectl -n <namespace> exec <release>-mariadb-0 -c mariadb -- bash /docker-entrypoint-initdb.d/10-monitoring.sh
   # PostgreSQL, created by a 2.0.0 version
   kubectl -n <namespace> exec <release>-postgresql-0 -c postgresql -- \
     bash /docker-entrypoint-initdb.d/10-monitoring.sh
   # PostgreSQL, upgraded from 1.x: its superuser is postgres, not the user of XWiki
   kubectl -n <namespace> exec <release>-postgresql-0 -c postgresql -- \
     env MONITOR_ADMIN=postgres bash /docker-entrypoint-initdb.d/10-monitoring.sh
   ```

The logs of the statements (slow query log, `log_min_duration_statement`) are sensitive: they hold values such as the
content of pages, and can hold credentials. Restrict who reads them before you send them to a Collector.

### Choice of the database

*From 1.x.* In 1.8.0, MySQL stayed enabled next to the other database. The upgrade stops, without any change, until you
say which one to use. To find the database that XWiki uses now:

```
kubectl -n <namespace> get configmap <fullname> -o jsonpath='{.data.DB_HOST}'
```

- Only `mariadb.enabled=true`: XWiki uses MariaDB. Set `mysql.enabled: false`.
- Only `postgresql.enabled=true`: XWiki uses MySQL. Set `mysql.enabled: true` and `postgresql.enabled: false`.

### MariaDB: set the version of XWiki

*From 1.x*, with `mysql.enabled=false`, `mariadb.enabled=true` and no `image.tag`.

The chart 1.x deployed the latest stable XWiki with MariaDB. The chart now deploys the LTS version by default, so the
upgrade of the chart would downgrade XWiki, which XWiki doesn't support. The chart doesn't detect it. After such a
downgrade XWiki starts and the pages are there, but the notifications and the activity stream don't work (`Could not
load codec 'Lucene912'`).

Set the exact version that you run now, for example:

```yaml
image:
  tag: 18.10.1-mariadb-tomcat
```

Do not use the tag `latest`: it is the image for MySQL, and XWiki doesn't start with it on MariaDB.

### Volumes of XWiki

*From 1.x and 2.0.0-Beta.1.* In a cluster, each node now has its own volume, and only the attachments are shared
(HELM-147). The upgrade copies the data to the volume of each node. It stops, without any change, until this value is
set:

- cluster (`cluster.enabled=true`): `persistence.shared.existingClaim: xwiki`;
- Deployment (`workloadStateful=false`): `persistence.existingClaim: xwiki`.

`persistence.perPodVolumes` is not used anymore: remove it, `false` is refused in a cluster.

#### Attachments on NFS

The exported directory and its files must be readable and writable by XWiki. With `root_squash`, the default of most
NFS servers, they must belong to the anonymous user of the server (often 65534):

- new cluster: otherwise the pods stay in `CreateContainerConfigError` ("failed to create subPath directory"). They
  start by themselves once the owner is changed;
- upgrade of a 1.x cluster: files that this user can't read stop the migration, with XWiki stopped and the data
  unchanged. Fix the rights, wait about a minute, and upgrade again.

To bind the claim created by the chart to your volume with `persistence.shared.selector`, also set
`persistence.shared.storageClass: "-"`. Tested with NFS 4.1 (NFS-Ganesha). With NFS-Ganesha 4.0.8 and NFS 4.2, the files
were read as zeros, also without XWiki: use 4.1.

#### Moving the attachments of a running cluster to S3

Set `persistence.shared.existingClaim` to the claim in use in the same upgrade, with `cluster.replicas: 1`: XWiki moves
the attachments when it starts, if the bucket is empty. Without it, the upgrade is refused.

### Solr

*From 1.x and 2.0.0-Beta.1.* The default version is now 9.11.0, instead of 8.11.4 in 1.8.0 and 9.4.1 in 2.0.0-Beta.1
(HELM-132). It works with XWiki 16.2.0 and later, and XWiki 18.10.0 and later needs at least Solr 9.11. If you set
`solr.image.tag` yourself, check it in the
[compatibility matrix](https://extensions.xwiki.org/xwiki/bin/view/Extension/Solr%20Search%20API#HSetuparemoteSolrserver).

From 1.x:

- the cores now come from the XWiki image: `solr.downloadCores` is replaced by `solr.loadCores`, which needs no setting
  by default;
- XWiki indexes its pages again and moves the notifications to the new cores;
- the label `run: solr` is replaced by `app.kubernetes.io/name: solr`.

The search of XWiki 18.10.1 failed in the tests with Solr 10.0.0 and 10.1.0: prefer Solr 9.

*From all the versions.* The Solr of the chart can now be monitored, which is disabled by default: `solr.modules` for
its traces, and `solr.metrics.podMonitor` for its metrics, with Solr 9.7 or later and the Prometheus Operator. If you
set `SOLR_MODULES` in `solr.extraEnvVars`, it still replaces the modules of the chart: keep `analysis-extras` in it,
which the search of XWiki needs, or remove it and use `solr.modules`.

### Images that run as a non-root user

XWiki now starts with them (HELM-164), for example with an image based on Jetty and Alpine:

- Set `securityContext.enabled: true`, so that XWiki can write in its volume. It is also needed to move an existing
  volume from an image that runs as root.
- To run the official image, made for root, as another user with `containerSecurityContext.enabled: true`, also set
  `containerSecurityContext.readOnlyRootFilesystem: true` and `initContainers.supportReadonly.enabled: true`.
- In a cluster, keep the default discovery `dnsPing`: `kubePing` doesn't work with these images, because it adds a file
  to the web application. `infinispan.enabled=true` is expected to fail for the same reason (not tested).

### Clusters

*From 1.x and 2.0.0-Beta.1.*

- The users log in again once, because of the new authentication keys shared by the nodes (HELM-148).
- The default discovery of the nodes is now `dnsPing` (HELM-144). To keep the previous one, set
  `cluster.jgroups.discovery: kubePing`.
- The scheduled jobs run on the first pod only, and can only be managed when the user is connected to it: the other
  nodes answer "The Scheduler is disabled" (HELM-150).
- The embedded Solr, `overrideDataConfigs=false` and `autoscaling.enabled=true` are refused (HELM-149).
- In 2.0.0-Beta.1, a node that started before Solr didn't record the events of its pages (HELM-160). They are recorded
  after the upgrade, but the missing ones can't be recovered.

### Start of XWiki

*From 1.x and 2.0.0-Beta.1.* XWiki now waits for the database and the Solr deployed by the chart before starting, 10
minutes by default, and doesn't start when one of them doesn't work (HELM-160, HELM-161). To not wait, set
`initContainers.database.enabled: false` or `initContainers.solr.enabled: false`. An external database or Solr is only
waited for when you set it to `true`.

### Special characters in the configuration

*From 1.x and 2.0.0-Beta.1.* The values of `customConfigs`, `customConfigsSecrets` and `javaOptsSecrets` are written
unchanged (HELM-162). If you escaped `/`, `&`, `|` or a backslash in them to work around the previous behaviour, remove
the escaping.

### Java agents

*From 1.x, 2.0.0-Beta.1 and Beta.2.* Glowroot and the Prometheus JMX exporter are downloaded with `curl`, which all the
supported images have, and checked against `glowroot.sha256` and `prometheus.javaagent.sha256` (HELM-167,
HELM-168). XWiki doesn't start when the downloaded file differs: if you set the `version` or the `url` of an agent,
also set its `sha256`, which can't be empty. An agent already in the volume is used without a check.

The default versions are now Glowroot 0.14.8, which supports Java 21 and 25, and the JMX exporter 1.7.0, downloaded
from GitHub. The JMX exporter 1.x renames some JVM metrics (e.g. `jvm_memory_bytes_used` is now
`jvm_memory_used_bytes`, see its [release notes](https://github.com/prometheus/jmx_exporter/releases/tag/1.0.1)) and
only serves the metrics on `/metrics`, which the PodMonitor of the chart uses: update your dashboards, or set
`prometheus.javaagent.version: 0.20.0` with its `url` and `sha256` to keep the previous version.

The PodMonitor of the JMX exporter is no longer created by default, so that `prometheus.javaagent.enabled=true` alone
installs on a cluster without the Prometheus Operator (HELM-168). If your Prometheus scrapes XWiki through this
PodMonitor, set `prometheus.podmonitor.enabled: true`: otherwise the upgrade deletes it and the metrics of XWiki stop.

All the enabled agents now start (HELM-165). Before, only the first one of `customJavaAgent`, Glowroot and the JMX
exporter was started, without any message: disable the ones that you don't want. Two JMX exporters stop XWiki at its
start: don't enable `prometheus.javaagent` when `customJavaAgent` or the image already starts one.

Glowroot 0.14.8 doesn't read what 0.14.0 recorded: it starts a new history in `glowroot/data/data.mv.db` of the
volume, and the old `data.h2.db` can be deleted. With Java 21 and 25, Glowroot 0.14.0 logged an error for each class
that it couldn't read, so the old files of `glowroot/log` can be large: they can be deleted too.

## If something goes wrong

### The upgrade is stopped

Helm only says that a job failed. The reason is in the log of the job:

```
kubectl -n <namespace> logs job/<fullname>-migrations
```

### A pod still fails after the values are fixed

Kubernetes doesn't replace a pod of a StatefulSet that was never ready. Delete this pod yourself after the upgrade.

### Field type '__sversion' already exists

This error can be in the log of one node at its first start after an upgrade from Solr 8. XWiki tries again and works,
and the notifications are kept, but a background task of XWiki can stay disabled on this node until its next restart:
restart the node once.

### Going back to the previous version of a cluster

Nothing is automatic. These steps were tested to 1.8.0 and 2.0.0-Beta.1, with an external database only.

With a database deployed by the chart, going back to 1.x was not tested: the upgrade changed its volume for the official
image. Keep a backup of the database made before the upgrade.

After an upgrade from 1.8.0, the notifications are expected to be lost unless you restore a copy of the volume of Solr
made before the upgrade (`xwiki-solr-data-<fullname>-solr-0`): XWiki moves the events to cores that Solr 8 can't read.
Restoring this copy was not tested.

1. Delete the StatefulSets. Their volumes are kept.

   ```
   kubectl -n <namespace> delete statefulset <fullname> <fullname>-solr --cascade=foreground
   ```

2. If extensions were installed or changed since the upgrade, replace the directory `extension` of the shared volume by
   the one of the volume `xwiki-data-<fullname>-0`.
3. Roll back, twice: the first one always fails with `original object PersistentVolumeClaim with the name "xwiki" not
   found`, the second one works.

   ```
   helm rollback <release> <revision> -n <namespace>
   ```

4. Before upgrading again, delete the claims `xwiki-data-<fullname>-0`, `xwiki-data-<fullname>-1`, etc. The migration
   refuses to overwrite them.

## Known problems

- With the official image 18.10.1 (Java 25), XWiki sometimes doesn't finish its start with `glowroot.enabled=true`
  until the startup probe restarts the container: 7 of 20 starts in the tests with Glowroot 0.14.8, alone or with the
  JMX exporter. XWiki waits, in the start of its Infinispan caches, for a thread blocked in Glowroot
  (`Transaction.startAuxThreadContext`). This wasn't seen with the official images 17.10.15 and 18.4.9, on the same
  Java 25 (40 starts), nor with 18.4.5 on Java 21 (14 starts). The pre-release 0.14.9-beta.2 blocked 14 of 20 starts
  on 18.10.1. Glowroot 0.14.0 doesn't support Java 21 and 25.
- `glowroot.enabled=true` doesn't work with the images that start Jetty 12 on the Java module path (`--module-path` in
  its Java command): XWiki isn't deployed (`IllegalAccessError`: a Jetty module "cannot access class org.glowroot...").
- After a network failure between the nodes of a cluster, restart them: a node can keep showing the old version of a
  page.
