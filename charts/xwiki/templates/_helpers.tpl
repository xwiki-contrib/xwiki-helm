{{/* vim: set filetype=mustache: */}}
{{/*
Expand the name of the chart.
*/}}
{{- define "xwiki.name" -}}
{{- include "common.names.name" . }}
{{- end -}}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
*/}}
{{- define "xwiki.fullname" -}}
{{- include "common.names.fullname" . }}
{{- end }}

{{- define "solr.fullname" -}}
{{- printf "%s-solr" (include "common.names.fullname" .) }}
{{- end }}

{{/*
Solr Common labels
*/}}
{{- define "solr.labels" -}}
run: solr
{{- end }}

{{/*
Selector labels
*/}}
{{- define "solr.selectorLabels" -}}
run: solr
{{- end }}

{{/*
Common labels
*/}}
{{- define "xwiki.labels" -}}
{{- include "common.labels.standard" . }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "xwiki.selectorLabels" -}}
{{- include "common.labels.matchLabels" . }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "xwiki.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (printf "%s-sa" (include "xwiki.fullname" .)) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Create the name of init scripts configmap
*/}}
{{- define "xwiki.initScripts" -}}
{{- printf "%s-init-scripts" (include "xwiki.fullname" .) }}
{{- end }}

{{/*
Istio cert name to be used
*/}}
{{- define "xwiki.istio.credentialName" -}}
{{- $secretName := .Values.istio.tls.secretName }}
{{- if $secretName }}
{{- printf "%s" (tpl $secretName $) -}}
{{- else }}
    {{- printf "%s-istio-cert" (include "xwiki.fullname" .) -}}
{{- end }}
{{- end }}

{{/*
Istio gateway name to be used
*/}}
{{- define "xwiki.istio.gatewayName" -}}
{{- $gatewayName := .Values.istio.externalGatewayName }}
{{- if $gatewayName }}
{{- printf "%s" (tpl $gatewayName $) -}}}
{{- else }}
{{- printf "%s-gateway" (include "xwiki.fullname" .) }}
{{- end }}
{{- end }}

{{/*
Define which image to use on XWiki
*/}}
{{- define "xwiki.imageName" -}}
{{- if .Values.image.tag }}
{{- printf "%s:%s" .Values.image.name .Values.image.tag -}}
{{- else if .Values.mysql.enabled }}
{{- printf "%s:lts-mysql-tomcat" .Values.image.name -}}
{{- else if .Values.postgresql.enabled }}
{{- printf "%s:lts-postgres-tomcat" .Values.image.name -}}
{{- else }}
{{- .Values.image.name -}}
{{- end }}
{{- end }}

{{/*
Define which image to use on Solr
*/}}
{{- define "solr.imageName" -}}
{{- $separator := ":" -}}
{{- $selector := .Values.solr.image.tag | toString -}}
{{- if .Values.solr.image.digest }}
    {{- $separator = "@" -}}
    {{- $selector = .Values.solr.image.digest | toString -}}
{{- end -}}
{{- if .Values.solr.image.registry }}
    {{- printf "%s/%s%s%s" .Values.solr.image.registry .Values.solr.image.repository $separator $selector -}}
{{- else -}}
    {{- printf "%s%s%s"  .Values.solr.image.repository $separator $selector -}}
{{- end -}}
{{- end }}


{{/*
Whether an entry of javaOptsSecrets or customConfigsSecrets is read from an existing Secret, which takes both its name
and its key. The value of any other entry is stored in the Secret of the chart.
*/}}
{{- define "xwiki.secretEntry.isExternal" -}}
{{- with .secret -}}
{{- if and .name .key -}}
true
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Port of the external database. Empty when it's not set or when the database is deployed by the chart.
*/}}
{{- define "xwiki.externalDB.port" -}}
{{- if not (or .Values.mysql.enabled .Values.mariadb.enabled .Values.postgresql.enabled) -}}
{{- .Values.externalDB.port -}}
{{- end -}}
{{- end -}}

{{/*
Database env vars
*/}}
{{- define "xwiki.database.env" }}
- name: DB_PASSWORD
  valueFrom:
    secretKeyRef:
    {{- if and .Values.externalDB.customKeyRef .Values.externalDB.customKeyRef.enabled }}
      name: {{ .Values.externalDB.customKeyRef.name | quote }}
      key:  {{ .Values.externalDB.customKeyRef.key  | quote }}
    {{- else if .Values.mysql.enabled }}
      name: "{{ .Release.Name }}-mysql"
      key: mysql-password
    {{- else if .Values.postgresql.enabled }}
      name: "{{ .Release.Name }}-postgresql"
      key: password
    {{- else }}
      name: {{ include "xwiki.fullname" . }}
      key: DB_PASSWORD
    {{- end }}
- name: DB_HOST
  valueFrom:
    configMapKeyRef:
      name: {{ include "xwiki.fullname" . }}
      key: DB_HOST
- name: DB_USER
  valueFrom:
    configMapKeyRef:
      name: {{ include "xwiki.fullname" . }}
      key: DB_USER
- name: DB_DATABASE
  valueFrom:
    configMapKeyRef:
      name: {{ include "xwiki.fullname" . }}
      key: DB_DATABASE
{{- if include "xwiki.externalDB.port" . }}
- name: DB_PORT
  valueFrom:
    configMapKeyRef:
      name: {{ include "xwiki.fullname" . }}
      key: DB_PORT
{{- end }}
{{- end }}

{{/*
Image for the database init container
*/}}
{{- define "xwiki.initContainer.database.image" -}}
  {{- if .Values.initContainers.database.image }}
{{ .Values.initContainers.database.image }}
  {{- else if .Values.mysql.enabled }}
{{ printf "%s:%s" .Values.mysql.image.repository .Values.mysql.image.tag }}
  {{- else if .Values.postgresql.enabled }}
{{ printf "%s:%s" .Values.postgresql.image.repository .Values.postgresql.image.tag }}
  {{- else if .Values.mariadb.enabled }}
{{ printf "%s:%s" .Values.mariadb.image.repository .Values.mariadb.image.tag }}
  {{- end }}
{{- end }}

{{/*
Command for the database init container
*/}}
{{- define "xwiki.initContainer.database.command" -}}
  {{- $port := include "xwiki.externalDB.port" . }}
  {{- if .Values.initContainers.database.command }}
{{ .Values.initContainers.database.command }}
  {{- else if or .Values.mysql.enabled .Values.mariadb.enabled (eq .Values.externalDB.type "mysql") (eq .Values.externalDB.type "mariadb") }}
mysqladmin ping -h $DB_HOST{{ if $port }} -P $DB_PORT{{ end }} -u $DB_USER -p$DB_PASSWORD
  {{- else if or .Values.postgresql.enabled (eq .Values.externalDB.type "postgresql") }}
PGPASSWORD=$DB_PASSWORD pg_isready -h $DB_HOST{{ if $port }} -p $DB_PORT{{ end }} -U $DB_USER -d $DB_DATABASE
  {{- end }}
{{- end }}

{{/*
Application server base path (tomcat or jetty).
*/}}
{{- define "xwiki.asPath" -}}
{{- if eq .Values.initContainers.supportReadonly.as "jetty" -}}
/var/lib/jetty
{{- else -}}
/usr/local/tomcat
{{- end -}}
{{- end -}}

{{/*
WEB-INF base path used for writable config volume mounts.
*/}}
{{- define "xwiki.changeableConfigsBasePath" -}}
{{- printf "%s/webapps/%s/WEB-INF" (include "xwiki.asPath" .) .Values.initContainers.supportReadonly.contextPath -}}
{{- end -}}

{{/*
Whether server.xml is seeded and mounted by the supportReadonly init container.
*/}}
{{- define "xwiki.customTomcatServer.supportReadonly" -}}
{{- if and .Values.initContainers.supportReadonly.enabled .Values.customTomcatServer.enabled (ne .Values.initContainers.supportReadonly.as "jetty") -}}true{{- end -}}
{{- end -}}

{{/*
Whether the jetty start.d directory is seeded and mounted by the supportReadonly
init container.
*/}}
{{- define "xwiki.jetty.supportReadonly" -}}
{{- if and .Values.initContainers.supportReadonly.enabled (eq .Values.initContainers.supportReadonly.as "jetty") -}}true{{- end -}}
{{- end -}}

{{/*
Volume mounts for writable config files copied by the supportReadonly init container.
*/}}
{{- define "xwiki.changeableConfigsVolumeMounts" -}}
{{- if .Values.initContainers.supportReadonly.enabled }}
{{- $base := include "xwiki.changeableConfigsBasePath" . }}
- name: changeable-configs
  mountPath: {{ $base }}/xwiki.cfg
  subPath: xwiki.cfg
- name: changeable-configs
  mountPath: {{ $base }}/xwiki.properties
  subPath: xwiki.properties
- name: changeable-configs
  mountPath: {{ $base }}/hibernate.cfg.xml
  subPath: hibernate.cfg.xml
- name: changeable-configs
  mountPath: {{ $base }}/web.xml
  subPath: web.xml
- name: changeable-configs
  mountPath: {{ $base }}/classes/logback.xml
  subPath: classes/logback.xml
- name: changeable-configs
  mountPath: {{ $base }}/observation/remote/jgroups
  subPath: observation/remote/jgroups
{{- if eq (include "xwiki.customTomcatServer.supportReadonly" .) "true" }}
- name: changeable-configs
  mountPath: {{ include "xwiki.asPath" . }}/conf/server.xml
  subPath: conf/server.xml
{{- end }}
{{- if eq (include "xwiki.jetty.supportReadonly" .) "true" }}
- name: changeable-configs
  mountPath: {{ include "xwiki.asPath" . }}/start.d
  subPath: start.d
{{- end }}
{{- end }}
{{- end -}}

{{/*
Volume mounts used by the main XWiki container. Reused by extra init
containers so they see the same data/config/entrypoint volumes (including
any user-defined extraVolumeMounts).
*/}}
{{- define "xwiki.volumeMounts" -}}
- name: xwiki-data
  mountPath: /usr/local/xwiki/data
- name: configmaps
  mountPath: /configmaps
{{- if and .Values.propertiesSecret.name .Values.propertiesSecret.key }}
- name: secretproperties
  mountPath: /secretproperties
  readOnly: true
{{- end }}
- name: entrypoint
  mountPath: /entrypoint
  readOnly: true
{{ include "xwiki.changeableConfigsVolumeMounts" . }}
{{- with .Values.extraVolumeMounts }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{/*
Log markers for init container execution start/end.
Use at the beginning of init container shell scripts.
*/}}
{{- define "xwiki.initContainer.execLog" -}}
echo "Starting init container: {{ . }}"
trap 'echo "Finished init container: {{ . }}"' EXIT
{{- end -}}

{{/*
Security context of the init containers that run the XWiki image and only write
to emptyDir volumes consumed by the main container (xwiki-secrets,
xwiki-changeable-configs). They must run as the same user as the main container,
otherwise the files they produce may not be readable/executable by it, so its
security context is used when defined. Falls back to the volumePermissions one.
*/}}
{{- define "xwiki.initContainer.securityContext" -}}
{{- if .Values.containerSecurityContext.enabled -}}
{{- omit .Values.containerSecurityContext "enabled" | toYaml -}}
{{- else if .Values.volumePermissions.containerSecurityContext.enabled -}}
{{- /* Those containers never change file ownership, so the capabilities needed
       by the xwiki-data-permissions container are not granted to them. */ -}}
{{- $fallback := omit .Values.volumePermissions.containerSecurityContext "enabled" "capabilities" -}}
{{- toYaml (merge $fallback (dict "capabilities" (dict "drop" (list "ALL")))) -}}
{{- end -}}
{{- end -}}

{{/*
Init Containers for secrets
*/}}
{{- define "xwiki.initContainersSecrets" -}}
{{- $fullName := include "xwiki.fullname" . -}}
- name: xwiki-secrets
  image: {{ include "xwiki.imageName" . }}
  imagePullPolicy: {{ .Values.image.pullPolicy }}
  command: ["/bin/sh", "-c"]
  args:
    - |
        {{ include "xwiki.initContainer.execLog" "xwiki-secrets" | nindent 8 }}
        cp /secrets/entrypoint /entrypoint/start.sh
        chmod 0550 /entrypoint/start.sh
      {{- range $key, $value := .Values.javaOptsSecrets }}
      {{- $keySanitised := regexReplaceAll "\\W+" $key "_" }}
        sed --in-place "s/{{ $keySanitised | upper }}/${ {{- $keySanitised | upper -}} }/g" /entrypoint/start.sh
      {{- end }}
      {{- range $_, $values := .Values.customConfigsSecrets }}
      {{- range $key, $_ := $values }}
      {{- $keySanitised := regexReplaceAll "\\W+" $key "_" }}
        sed --in-place "s/{{ $keySanitised | upper }}/${ {{- $keySanitised | upper -}} }/g" /entrypoint/start.sh
      {{- end }}
      {{- end }}
  {{- with (include "xwiki.initContainer.securityContext" .) }}
  securityContext:
    {{- . | nindent 4 }}
  {{- end }}
  resources:
    {{- toYaml .Values.resources | nindent 4 }}
  env:
  {{- range $key, $value := .Values.javaOptsSecrets }}
    {{- $keySanitised := regexReplaceAll "\\W+" $key "_" }}
    - name: {{ $keySanitised | upper }}
      valueFrom:
        secretKeyRef:
          {{- if include "xwiki.secretEntry.isExternal" $value }}
          name: {{ $value.secret.name | quote }}
          key: {{ $value.secret.key | quote }}
          {{- else }}
          name: {{ $fullName | quote }}
          key: {{ $keySanitised | quote }}
          {{- end }}
  {{- end }}
  {{- range $_, $values := .Values.customConfigsSecrets }}
    {{- range $key, $value := $values }}
      {{- $keySanitised := regexReplaceAll "\\W+" $key "_" }}
    - name: {{ $keySanitised | upper }}
      valueFrom:
        secretKeyRef:
          {{- if include "xwiki.secretEntry.isExternal" $value }}
          name: {{ $value.secret.name | quote }}
          key: {{ $value.secret.key | quote }}
          {{- else }}
          name: {{ $fullName | quote }}
          key: {{ $keySanitised | quote }}
          {{- end }}
    {{- end }}
  {{- end }}
  volumeMounts:
    - name: secrets
      mountPath: /secrets
    - name: entrypoint
      mountPath: /entrypoint
{{- end }}

{{/*
Init container that seeds writable config files from the image layer.
*/}}
{{- define "xwiki.initSupportReadonly" -}}
{{- if .Values.initContainers.supportReadonly.enabled }}
- name: xwiki-changeable-configs
  image: {{ include "xwiki.imageName" . }}
  imagePullPolicy: {{ .Values.image.pullPolicy }}
  command: ["/bin/bash", "-ec"]
  args:
    - |
      {{ include "xwiki.initContainer.execLog" "xwiki-changeable-configs" | nindent 6 }}
      WEBINF="{{ include "xwiki.asPath" . | quote }}/webapps/{{ .Values.initContainers.supportReadonly.contextPath }}/WEB-INF"
      DEST="/changeable-configs"

      mkdir -p "${DEST}/classes" "${DEST}/observation/remote/jgroups"

      cp "${WEBINF}/xwiki.cfg"          "${DEST}/xwiki.cfg"
      cp "${WEBINF}/xwiki.properties"   "${DEST}/xwiki.properties"
      cp "${WEBINF}/hibernate.cfg.xml"  "${DEST}/hibernate.cfg.xml"
      cp "${WEBINF}/web.xml"            "${DEST}/web.xml"

      if [ -f "${WEBINF}/classes/logback.xml" ]; then
        cp "${WEBINF}/classes/logback.xml" "${DEST}/classes/logback.xml"
      fi

      if [ -d "${WEBINF}/observation/remote/jgroups" ]; then
        cp -a "${WEBINF}/observation/remote/jgroups/." "${DEST}/observation/remote/jgroups/"
      fi
      {{- if eq (include "xwiki.customTomcatServer.supportReadonly" .) "true" }}
      AS_PATH="{{ include "xwiki.asPath" . }}"
      mkdir -p "${DEST}/conf"
      cp "${AS_PATH}/conf/server.xml" "${DEST}/conf/server.xml"
      {{- end }}
      {{- if eq (include "xwiki.jetty.supportReadonly" .) "true" }}
      AS_PATH="{{ include "xwiki.asPath" . }}"
      mkdir -p "${DEST}/start.d"
      if [ -d "${AS_PATH}/start.d" ]; then
        cp -a "${AS_PATH}/start.d/." "${DEST}/start.d/"
      fi
      {{- end }}
      echo "Listing all loaded configs from changeable-configs directory"
      ls ${DEST}/*
  {{- if .Values.initContainers.supportReadonly.containerSecurityContext.enabled }}
  securityContext:
    {{- omit .Values.initContainers.supportReadonly.containerSecurityContext "enabled" | toYaml | nindent 4 }}
  {{- else }}
  {{- with (include "xwiki.initContainer.securityContext" .) }}
  securityContext:
    {{- . | nindent 4 }}
  {{- end }}
  {{- end }}
  {{- if .Values.initContainers.supportReadonly.resources }}
  resources:
    {{- toYaml .Values.initContainers.supportReadonly.resources | nindent 4 }}
  {{- else }}
  resources:
    {{- toYaml .Values.resources | nindent 4 }}
  {{- end }}
  volumeMounts:
    - name: changeable-configs
      mountPath: /changeable-configs
{{- end }}
{{- end }}

{{/*
Init Containers
*/}}
{{- define "xwiki.initContainers" -}}
  {{- if and .Values.volumePermissions.enabled .Values.persistence.enabled }}
- name: xwiki-data-permissions
  image: {{ include "xwiki.imageName" . }}
  imagePullPolicy: {{ .Values.image.pullPolicy }}
  command:
    - /bin/sh
    - -ec
  args:
    - |
      {{ include "xwiki.initContainer.execLog" "xwiki-data-permissions" | nindent 6 }}
      chown -R "{{ .Values.containerSecurityContext.runAsUser }}:{{ .Values.securityContext.fsGroup }}" /usr/local/xwiki/data
  {{- if .Values.volumePermissions.containerSecurityContext.enabled }}
  securityContext: {{- omit .Values.volumePermissions.containerSecurityContext "enabled" | toYaml | nindent 4 }}
  {{- end }}
  resources:
    {{- toYaml .Values.resources | nindent 4 }}
  volumeMounts:
    - name: xwiki-data
      mountPath: /usr/local/xwiki/data
  {{- end }}
  {{- if .Values.initContainers.database.enabled }}
- name: wait-for-db
  {{- if .Values.initContainers.database.containerSecurityContext.enabled }}
  securityContext:
    {{- omit .Values.initContainers.database.containerSecurityContext "enabled" | toYaml | nindent 4 }}
  {{- end }}
  resources:
    {{- toYaml .Values.resources | nindent 4 }}
  env:
    {{- include "xwiki.database.env" . | nindent 4 }}
    - name: CHECK_DB
      value: {{ include "xwiki.initContainer.database.command" . | trim | quote }}
    - name: DB_CHECK_RETRIES
      value: {{ .Values.initContainers.database.retries | default 30 | quote }}
    - name: DB_CHECK_INTERVAL
      value: {{ .Values.initContainers.database.retryInterval | default 1 | quote }}
    - name: DB_CHECK_TIMEOUT
      value: {{ .Values.initContainers.database.timeout | default 5 | quote }}
  image: {{ include "xwiki.initContainer.database.image" . | trim | quote }}
  command:
    - /bin/sh
    - -c
  args:
    - |
      echo "Starting init container: wait-for-db"
      for i in $(seq 1 "${DB_CHECK_RETRIES:-30}"); do
        if timeout "${DB_CHECK_TIMEOUT:-5}" sh -c "$CHECK_DB"; then
          echo "Database is ready!"
          echo "Finished init container: wait-for-db"
          exit 0
        fi
        echo "Waiting for database... (attempt $i)"
        sleep "${DB_CHECK_INTERVAL:-1}"
      done
      echo "Database is not ready!"
      echo "Finished init container: wait-for-db"
      exit 1
  {{- end }}
  {{- if .Values.initContainers.solr.enabled }}
- name: wait-for-solr
  {{- if .Values.initContainers.solr.image }}
  image: {{ .Values.initContainers.solr.image }}
  {{- else }}
  image: {{ (include "xwiki.imageName" .) }}
  {{- end }}
  command:
    - /bin/sh
    - -c
    - |
      echo "Starting init container: wait-for-solr"
      for i in $(seq 1 30); do
        if curl --silent --connect-timeout "15000" "$SOLR_BASEURL/admin/info/system" | grep '"status":0'; then
          echo "Solr is ready!"
          echo "Finished init container: wait-for-solr"
          exit 0
        fi
        echo "Waiting for Solr..."
        sleep 1
      done
      echo "Solr is not ready!"
      echo "Finished init container: wait-for-solr"
      exit 1
  {{- if .Values.initContainers.solr.containerSecurityContext.enabled }}
  securityContext:
    {{- omit .Values.initContainers.solr.containerSecurityContext "enabled" | toYaml | nindent 4 }}
  {{- end }}
  {{- if .Values.initContainers.solr.resources }}
  resources:
    {{- toYaml .Values.initContainers.solr.resources | nindent 4 }}
  {{- else }}
  resources:
    {{- toYaml .Values.resources | nindent 4 }}
  {{- end }}
  env:
    - name: SOLR_BASEURL
      valueFrom:
        configMapKeyRef:
          name: {{ include "xwiki.fullname" . }}
          key: SOLR_BASEURL
  {{- end }}
{{- end }}

{{/*
Extra user-defined init containers.
*/}}
{{- define "xwiki.extraInitContainers" -}}
{{- range $name, $spec := .Values.extraInitContainers }}
{{- if $spec.enabled }}
- name: {{ $name }}
  image: {{ $spec.image | default (include "xwiki.imageName" $) | quote }}
  imagePullPolicy: {{ $spec.imagePullPolicy | default $.Values.image.pullPolicy }}
  {{- if $spec.securityContext }}
  securityContext:
    {{- toYaml $spec.securityContext | nindent 4 }}
  {{- else if $.Values.securityContext.enabled }}
      securityContext: {{- omit $.Values.securityContext "enabled" | toYaml | nindent 4 }}
  {{- end }}
  {{- if $spec.script }}
  command:
    - /bin/sh
    - -ec
  args:
    - |
      {{ include "xwiki.initContainer.execLog" $name | nindent 6 }}
      {{- $spec.script | nindent 6 }}
  {{- else }}
  {{- with $spec.command }}
  command:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- with $spec.args }}
  args:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- end }}
  {{- if or $spec.env $spec.includeDatabaseEnv }}
  env:
    {{- if $spec.includeDatabaseEnv }}
    {{- include "xwiki.database.env" $ | nindent 4 }}
    {{- end }}
    {{- with $spec.env }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
  {{- end }}
  {{- with $spec.envFrom }}
  envFrom:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- if $spec.resources }}
  resources:
    {{- toYaml $spec.resources | nindent 4 }}
  {{- else }}
  resources:
    {{- toYaml $.Values.resources | nindent 4 }}
  {{- end }}
  volumeMounts:
    {{- if $spec.volumeMounts }}
    {{- toYaml $spec.volumeMounts | nindent 4 }}
    {{- else }}
    {{- include "xwiki.volumeMounts" $ | nindent 4 }}
    {{- end }}
{{- end }}
{{- end }}
{{- end -}}


{{/*
JGroups discovery used by the XWiki cluster: dnsPing, kubePing or tcpPing.
*/}}
{{- define "xwiki.jgroups.discovery" -}}
{{- $discovery := .Values.cluster.jgroups.discovery | default "kubePing" -}}
{{- if not (has $discovery (list "dnsPing" "kubePing" "tcpPing")) -}}
{{- fail (printf "cluster.jgroups.discovery must be dnsPing, kubePing or tcpPing, not %q" $discovery) -}}
{{- end -}}
{{- $discovery -}}
{{- end -}}

{{/*
Name of the JGroups channel: XWiki reads its configuration from
WEB-INF/observation/remote/jgroups/<channel>.xml. Naming it after the discovery keeps the channel of existing
KUBE_PING clusters unchanged and tells in the logs which discovery a node uses.
*/}}
{{- define "xwiki.jgroups.channel" -}}
{{- include "xwiki.jgroups.discovery" . | lower -}}
{{- end -}}

{{/*
Whether the cluster needs the headless Service: DNS_PING queries its records, and TCPPING reaches the pods by the
names it gives them. KUBE_PING lists the pods through the Kubernetes API instead.
*/}}
{{- define "xwiki.jgroups.headlessService.enabled" -}}
{{- if and .Values.cluster.enabled (ne (include "xwiki.jgroups.discovery" .) "kubePing") -}}
true
{{- end -}}
{{- end -}}

{{/*
Name of the headless Service used for the JGroups discovery.
*/}}
{{- define "xwiki.jgroups.headlessService.name" -}}
{{- $default := printf "%s-headless" (include "xwiki.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- default $default .Values.cluster.jgroups.headlessServiceName -}}
{{- end -}}

{{/*
Fully qualified name of the headless Service. DNS_PING queries the DNS server directly, without the search domains
of the pod, so the name has to be complete.
*/}}
{{- define "xwiki.jgroups.headlessService.fqdn" -}}
{{- $domain := .Values.cluster.jgroups.clusterDomain | default "cluster.local" -}}
{{- printf "%s.%s.svc.%s" (include "xwiki.jgroups.headlessService.name" .) .Release.Namespace $domain -}}
{{- end -}}

{{/*
TCPPING members: the configured list, or one entry per StatefulSet pod.
*/}}
{{- define "xwiki.jgroups.tcpPing.initialHosts" -}}
{{- if .Values.cluster.jgroups.tcp_ping.initialHosts -}}
{{- join "," .Values.cluster.jgroups.tcp_ping.initialHosts -}}
{{- else -}}
{{- $fullName := include "xwiki.fullname" . -}}
{{- $service := include "xwiki.jgroups.headlessService.fqdn" . -}}
{{- $hosts := list -}}
{{- range $index := until (int .Values.cluster.replicas) -}}
{{- $hosts = append $hosts (printf "%s-%d.%s[%v]" $fullName $index $service $.Values.cluster.jgroups.port) -}}
{{- end -}}
{{- join "," $hosts -}}
{{- end -}}
{{- end -}}

{{/*
JGroups channel configuration. Only the discovery protocol depends on cluster.jgroups.discovery. It needs JGroups 5:
JGroups 4 rejects the bundler.max_size, diag.enabled and use_virtual_threads attributes of TCP.
*/}}
{{- define "xwiki.jgroups.config" -}}
{{- $discovery := include "xwiki.jgroups.discovery" . -}}
<config xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
        xmlns="urn:org:jgroups"
        xsi:schemaLocation="urn:org:jgroups http://www.jgroups.org/schema/jgroups.xsd">
    <TCP external_addr="${JGROUPS_EXTERNAL_ADDR:match-interface:eth0}"
      bind_addr="site_local,match-interface:eth0"
      bind_port="{{ .Values.cluster.jgroups.port }}"
      port_range="0"
      recv_buf_size="${tcp.recv_buf_size:512k}"
      send_buf_size="${tcp.send_buf_size:512k}"
      bundler.max_size="64K"
      diag.enabled="true"
      thread_naming_pattern="cl"
      sock_conn_timeout="300"

      use_virtual_threads="${use_fibers:false}"
      thread_pool.min_threads="0"
      thread_pool.max_threads="20"
      thread_pool.keep_alive_time="30000" />

    {{- if eq $discovery "kubePing" }}

    <org.jgroups.protocols.kubernetes.KUBE_PING
        port_range="1"
        namespace="{{ .Release.Namespace }}"
        labels="app.kubernetes.io/instance={{ .Release.Name }},app.kubernetes.io/name={{ include "common.names.name" . }}"
    />
    {{- else if eq $discovery "dnsPing" }}

    <dns.DNS_PING dns_query="{{ include "xwiki.jgroups.headlessService.fqdn" . }}"
        dns_record_type="A" />
    {{- else }}

    <TCPPING initial_hosts="${jgroups.tcpping.initial_hosts:{{ include "xwiki.jgroups.tcpPing.initialHosts" . }}}"
        port_range="0" />
    {{- end }}

    <MERGE3  min_interval="10000"
            max_interval="30000"/>
    <FD_SOCK/>
    <FD_ALL timeout="9000" interval="3000" />
    <VERIFY_SUSPECT timeout="1500"  />
    <BARRIER />
    <pbcast.NAKACK2 use_mcast_xmit="false"
                  discard_delivered_msgs="true"/>
    <UNICAST3 />
    <pbcast.STABLE desired_avg_gossip="50000"
                  max_bytes="4M"/>
    <pbcast.GMS print_local_addr="true" join_timeout="3000"/>
    <UFC max_credits="2M"
        min_threshold="0.4"/>
    <MFC max_credits="2M"
        min_threshold="0.4"/>
    <FRAG2 frag_size="60K"  />
    <pbcast.STATE_TRANSFER/>
</config>
{{- end -}}

{{/*
Warnings about settings that are accepted but cannot give a properly working XWiki, one per line. They are shown in the
notes of the release and in the log of the XWiki container, since GitOps tools do not show the notes.
They are printed by a shell script, between single quotes: don't use that character.
*/}}
{{- define "xwiki.warnings" -}}
{{- $warnings := list -}}
{{- $configs := .Values.customConfigs | default dict -}}
{{- $properties := get $configs "xwiki.properties" | default dict -}}
{{- if .Values.autoscaling.enabled -}}
{{- $warnings = append $warnings "autoscaling.enabled=true is not supported. Set a fixed number of nodes with cluster.replicas." -}}
{{- end -}}
{{- if .Values.cluster.enabled -}}
{{- $warnings = append $warnings "XWiki clustering is experimental in this chart (1.x). Test your setup before relying on it." -}}
{{- if not (or .Values.solr.enabled (eq (toString (get $properties "solr.type")) "remote")) -}}
{{- $warnings = append $warnings "The cluster uses the embedded Solr (solr.enabled=false): each node keeps its own notifications, activity stream and ratings." -}}
{{- end -}}
{{- if and .Values.ingress.enabled (ne (toString (get (.Values.ingress.annotations | default dict) "nginx.ingress.kubernetes.io/affinity")) "cookie") -}}
{{- $warnings = append $warnings "The Ingress does not set the cookie affinity of ingress-nginx. Make sure that your ingress controller sends each visitor to the same XWiki node." -}}
{{- end -}}
{{- if and .Values.workloadStateful .Values.persistence.enabled .Values.persistence.perPodVolumes -}}
{{- if not (or (get $properties "store.file.directory") (eq (toString (get $properties "store.blobStoreType")) "s3")) -}}
{{- $warnings = append $warnings "persistence.perPodVolumes=true without a shared attachment store (store.file.directory or S3) in customConfigs: each node only has the attachments uploaded to it." -}}
{{- end -}}
{{- end -}}
{{- else if gt (int .Values.cluster.replicas) 1 -}}
{{- $warnings = append $warnings "cluster.replicas is above 1 but cluster.enabled=false: the nodes do not tell each other about their changes and show outdated content." -}}
{{- end -}}
{{- if .Values.podDisruptionBudget.enabled -}}
{{- $minAvailable := toString .Values.podDisruptionBudget.minAvailable -}}
{{- if or (eq $minAvailable "100%") (and (regexMatch "^[0-9]+$" $minAvailable) (ge (int $minAvailable) (int .Values.cluster.replicas)) (gt (int $minAvailable) 0)) -}}
{{- $warnings = append $warnings "podDisruptionBudget.minAvailable is not below cluster.replicas: draining a Kubernetes node that runs XWiki is blocked." -}}
{{- end -}}
{{- end -}}
{{- join "\n" $warnings -}}
{{- end -}}
