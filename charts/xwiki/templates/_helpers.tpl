{{/* vim: set filetype=mustache: */}}
{{/*
Expand the name of the chart.
*/}}
{{- define "xwiki.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end -}}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
*/}}
{{- define "xwiki.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "xwiki.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "solr.fullname" -}}
{{- printf "%s-solr" (include "xwiki.fullname" .) }}
{{- end }}

{{/*
Solr Common labels
*/}}
{{- define "solr.labels" -}}
{{ include "solr.selectorLabels" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ include "xwiki.chart" . }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "solr.selectorLabels" -}}
app.kubernetes.io/name: solr
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "xwiki.labels" -}}
app.kubernetes.io/name: {{ include "xwiki.name" . }}
helm.sh/chart: {{ include "xwiki.chart" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- with .Chart.AppVersion }}
app.kubernetes.io/version: {{ . | quote }}
{{- end }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "xwiki.selectorLabels" -}}
app.kubernetes.io/name: {{ include "xwiki.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Renders a value that contains template.
Usage: {{ include "xwiki.tplvalues.render" (dict "value" .Values.path.to.the.Value "context" $) }}
*/}}
{{- define "xwiki.tplvalues.render" -}}
{{- $value := typeIs "string" .value | ternary .value (.value | toYaml) }}
{{- if contains "{{" (toJson .value) }}
{{- tpl $value .context }}
{{- else }}
{{- $value }}
{{- end }}
{{- end -}}

{{/*
Storage class of a volume claim, "-" disables the dynamic provisioning.
Usage: {{ include "xwiki.storageClass" (dict "persistence" .Values.path.to.the.persistence "global" .Values.global) }}
*/}}
{{- define "xwiki.storageClass" -}}
{{- $storageClass := (.global).storageClass | default .persistence.storageClass | default (.global).defaultStorageClass | default "" -}}
{{- if eq "-" $storageClass -}}
storageClassName: ""
{{- else if $storageClass -}}
storageClassName: {{ $storageClass }}
{{- end -}}
{{- end -}}

{{/*
Labels and annotations of the volume of XWiki, empty when there are none
*/}}
{{- define "xwiki.persistence.claimMetadata" -}}
{{- with .Values.persistence.annotations }}
annotations: {{- include "xwiki.tplvalues.render" (dict "value" . "context" $) | nindent 2 }}
{{- end }}
{{- with .Values.persistence.labels }}
labels: {{- include "xwiki.tplvalues.render" (dict "value" . "context" $) | nindent 2 }}
{{- end }}
{{- end }}

{{/*
Specification of a volume claim
Usage: {{ include "xwiki.persistence.claimSpec" (dict "persistence" .Values.path.to.the.persistence "context" $) }}
*/}}
{{- define "xwiki.persistence.claimSpec" -}}
accessModes:
{{- range .persistence.accessModes }}
  - {{ . | quote }}
{{- end }}
{{- with .persistence.dataSource }}
dataSource: {{- include "xwiki.tplvalues.render" (dict "value" . "context" $.context) | nindent 2 }}
{{- end }}
resources:
  requests:
    storage: {{ .persistence.size | quote }}
{{- with .persistence.selector }}
selector: {{- include "xwiki.tplvalues.render" (dict "value" . "context" $.context) | nindent 2 }}
{{- end }}
{{ include "xwiki.storageClass" (dict "persistence" .persistence "global" .context.Values.global) }}
{{- end }}

{{/*
Whether the chart creates the claim of the volume of XWiki: only a StatefulSet creates it by itself
(returns "true" or "")
*/}}
{{- define "xwiki.persistence.createsClaim" -}}
{{- if and .Values.persistence.enabled (not .Values.workloadStateful) -}}
{{- if not (or .Values.persistence.existingClaim .Values.persistence.customVolume) -}}true{{- end -}}
{{- end -}}
{{- end }}

{{/*
Name of the claim mounted by all the pods of XWiki, empty when there is none
*/}}
{{- define "xwiki.persistence.claimName" -}}
{{- if and .Values.persistence.enabled .Values.persistence.existingClaim -}}
{{- tpl .Values.persistence.existingClaim . -}}
{{- else if include "xwiki.persistence.createsClaim" . -}}
{{- include "xwiki.fullname" . -}}
{{- end -}}
{{- end }}

{{/*
Directory of the attachments, of the deleted attachments and of the deleted documents, the default one of XWiki
*/}}
{{- define "xwiki.attachments.directory" -}}
/usr/local/xwiki/data/store/file
{{- end }}

{{/*
Whether the administrator configured where the attachments are: in S3, in another directory, or in an extra volume
(returns "true" or "")
*/}}
{{- define "xwiki.attachments.isConfigured" -}}
{{- $default := include "xwiki.attachments.directory" . -}}
{{- $properties := get (.Values.customConfigs | default dict) "xwiki.properties" | default dict -}}
{{- $directory := get $properties "store.file.directory" | default $default | toString | trimSuffix "/" -}}
{{- $mountPaths := list -}}
{{- range .Values.extraVolumeMounts -}}
{{- $mountPaths = append $mountPaths (.mountPath | toString | trimSuffix "/") -}}
{{- end -}}
{{- $isS3 := eq (toString (get $properties "store.blobStoreType")) "s3" -}}
{{- if or $isS3 (ne $directory $default) (has $default $mountPaths) -}}
true
{{- end -}}
{{- end }}

{{/*
Where the volume of the attachments shared by the XWiki cluster nodes comes from: "existingClaim", "customVolume" or
"claim" (created by the chart). Empty when there is none.
*/}}
{{- define "xwiki.persistence.shared" -}}
{{- if and .Values.cluster.enabled .Values.persistence.enabled -}}
{{- if .Values.persistence.shared.existingClaim -}}
existingClaim
{{- else if .Values.persistence.shared.customVolume -}}
customVolume
{{- else if not (include "xwiki.attachments.isConfigured" .) -}}
claim
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Name of the claim of the attachments shared by the XWiki cluster nodes, empty with a custom volume
*/}}
{{- define "xwiki.persistence.sharedClaimName" -}}
{{- $shared := include "xwiki.persistence.shared" . -}}
{{- if eq $shared "existingClaim" -}}
{{- tpl .Values.persistence.shared.existingClaim . -}}
{{- else if eq $shared "claim" -}}
{{- printf "%s-shared" (include "xwiki.fullname" .) -}}
{{- end -}}
{{- end }}

{{/*
Definition of the volume of the attachments shared by the XWiki cluster nodes
*/}}
{{- define "xwiki.persistence.sharedVolume" -}}
{{- with include "xwiki.persistence.sharedClaimName" . -}}
persistentVolumeClaim:
  claimName: {{ . }}
{{- else -}}
{{- toYaml .Values.persistence.shared.customVolume -}}
{{- end -}}
{{- end }}

{{/*
Names of the authentication keys that the chart has to provide, separated by commas. All the nodes of a cluster need
the same validationKey and encryptionKey, otherwise the login cookie created by a node is rejected by the others.
A key set by the administrator in xwiki.cfg is left out: XWiki doesn't read these keys from xwiki.properties.
Empty without cluster.
*/}}
{{- define "xwiki.authenticationKeys" -}}
{{- $keys := list -}}
{{- if .Values.cluster.enabled -}}
{{- $configs := get (.Values.customConfigs | default dict) "xwiki.cfg" | default dict -}}
{{- $secrets := get (.Values.customConfigsSecrets | default dict) "xwiki.cfg" | default dict -}}
{{- range $key := list "validationKey" "encryptionKey" -}}
{{- $property := printf "xwiki.authentication.%s" $key -}}
{{- if not (or (get $configs $property) (get $secrets $property)) -}}
{{- $keys = append $keys $key -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- join "," $keys -}}
{{- end }}

{{/*
Name of the resources generating the authentication keys, and of the Secret that contains them
*/}}
{{- define "xwiki.authenticationKeys.fullname" -}}
{{- printf "%s-authentication-keys" (include "xwiki.fullname" . | trunc 43 | trimSuffix "-") -}}
{{- end }}

{{/*
Name of the Secret of the authentication keys: the one of the administrator, or the generated one
*/}}
{{- define "xwiki.authenticationKeys.secretName" -}}
{{- with .Values.cluster.authenticationKeys.existingSecret -}}
{{- tpl . $ -}}
{{- else -}}
{{- include "xwiki.authenticationKeys.fullname" . -}}
{{- end -}}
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
{{- $type := include "xwiki.database.type" . -}}
{{- $variants := dict "mariadb" "mariadb" "mysql" "mysql" "postgresql" "postgres" -}}
{{- if .Values.image.tag }}
{{- printf "%s:%s" .Values.image.name .Values.image.tag -}}
{{- else if $type }}
{{- printf "%s:lts-%s-tomcat" .Values.image.name (get $variants $type) -}}
{{- else if hasKey $variants (toString .Values.externalDB.type) }}
{{- printf "%s:stable-%s-tomcat" .Values.image.name (get $variants .Values.externalDB.type) -}}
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
Image of the init container loading the Solr cores, the XWiki image by default
*/}}
{{- define "solr.loadCores.imageName" -}}
{{- with .Values.solr.loadCores.image -}}
{{- if .repository -}}
    {{- $name := .repository -}}
    {{- if .registry -}}
        {{- $name = printf "%s/%s" .registry .repository -}}
    {{- end -}}
    {{- if .digest -}}
        {{- printf "%s@%s" $name .digest -}}
    {{- else -}}
        {{- printf "%s:%s" $name (.tag | default "latest" | toString) -}}
    {{- end -}}
{{- else -}}
    {{- include "xwiki.imageName" $ -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Major version of Solr, found in the tag of the image by default
*/}}
{{- define "solr.majorVersion" -}}
{{- .Values.solr.majorVersion | default (regexFind "^[0-9]+" (.Values.solr.image.tag | toString)) }}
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
Names of the environment variables of the init container xwiki-secrets, and of the files where it writes their values:
one per entry of javaOptsSecrets and customConfigsSecrets, separated by spaces
*/}}
{{- define "xwiki.secretEntries.names" -}}
{{- $names := list -}}
{{- range $key, $_ := .Values.javaOptsSecrets -}}
{{- $names = append $names (regexReplaceAll "\\W+" $key "_" | upper) -}}
{{- end -}}
{{- range $_, $values := .Values.customConfigsSecrets -}}
{{- range $key, $_ := $values -}}
{{- $names = append $names (regexReplaceAll "\\W+" $key "_" | upper) -}}
{{- end -}}
{{- end -}}
{{- $names | uniq | join " " -}}
{{- end -}}

{{/*
A value as one word of a shell script, between single quotes. Null gives an empty word.
*/}}
{{- define "xwiki.shellQuote" -}}
{{- $value := "" -}}
{{- if not (kindIs "invalid" .) -}}
{{- $value = toString . -}}
{{- end -}}
{{- printf "'%s'" (replace "'" "'\\''" $value) -}}
{{- end -}}

{{/*
Port of the external database. Empty when it's not set or when the database is deployed by the chart.
*/}}
{{- define "xwiki.externalDB.port" -}}
{{- if not (include "xwiki.database.type" .) -}}
{{- .Values.externalDB.port -}}
{{- end -}}
{{- end -}}

{{/*
Whether mysql.enabled is left unset: null, or an empty string (returns "true" or "")
*/}}
{{- define "xwiki.database.mysql.isUnset" -}}
{{- if or (kindIs "invalid" .Values.mysql.enabled) (eq (toString .Values.mysql.enabled) "") -}}true{{- end -}}
{{- end }}

{{/*
Type of the database deployed by the chart (mariadb, mysql or postgresql), empty when an external one is used: the
database enabled explicitly, else mysql when mysql.enabled is unset and there is no external database.
*/}}
{{- define "xwiki.database.type" -}}
{{- $enabled := list -}}
{{- range $type := list "mariadb" "mysql" "postgresql" -}}
{{- if (index $.Values $type).enabled -}}
{{- $enabled = append $enabled $type -}}
{{- end -}}
{{- end -}}
{{- if gt (len $enabled) 1 -}}
{{- $names := join ", " $enabled -}}
{{- fail (printf "Only one database can be enabled, not %s: set <database>.enabled=false for the others" $names) -}}
{{- else if $enabled -}}
{{- first $enabled -}}
{{- else if and (include "xwiki.database.mysql.isUnset" .) (not .Values.externalDB.host) -}}
mysql
{{- end -}}
{{- end }}

{{/*
Name of the resources (and so the host) of the database deployed by the chart
*/}}
{{- define "xwiki.database.fullname" -}}
{{- printf "%s-%s" .Release.Name (include "xwiki.database.type" .) }}
{{- end }}

{{/*
Image of the database deployed by the chart
*/}}
{{- define "xwiki.database.image" -}}
{{- with (index .Values (include "xwiki.database.type" .)).image }}
{{- printf "%s:%s" .repository (.tag | toString) }}
{{- end }}
{{- end }}

{{/*
Major version of the PostgreSQL image deployed by the chart: postgresql.image.majorVersion, else the number starting the
tag. It is the name of the directory of the data in the volume, so it is required.
*/}}
{{- define "xwiki.postgresql.major" -}}
{{- with .Values.postgresql.image -}}
{{- $major := .majorVersion | default "" | toString | default (regexFind "^[0-9]+" (.tag | toString)) -}}
{{- if not $major -}}
{{- fail (printf "postgresql.image.majorVersion is required: the major version cannot be found from the tag %q" (.tag | toString)) -}}
{{- end -}}
{{- $major -}}
{{- end -}}
{{- end }}

{{/*
Directory of the data of PostgreSQL in the volume (mounted on /var/lib/postgresql): the layout of the official image
since PostgreSQL 18, used for all the versions so that the volume holds the clusters of two majors during an upgrade
with pg_upgrade (see files/migrations/0003-postgresql-major-upgrade.sh)
*/}}
{{- define "xwiki.postgresql.dataDir" -}}
{{- printf "/var/lib/postgresql/%s/docker" (include "xwiki.postgresql.major" .) -}}
{{- end }}

{{/*
Port of the database deployed by the chart
*/}}
{{- define "xwiki.database.port" -}}
{{- ternary 5432 3306 (eq (include "xwiki.database.type" .) "postgresql") }}
{{- end }}

{{/*
Command used by the probes of the database deployed by the chart
*/}}
{{- define "xwiki.database.probeCommand" -}}
{{- $type := include "xwiki.database.type" . -}}
{{- if eq $type "postgresql" -}}
pg_isready -h 127.0.0.1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"
{{- else if eq $type "mariadb" -}}
mariadb-admin ping -h 127.0.0.1 -uroot -p"$MARIADB_ROOT_PASSWORD"
{{- else -}}
mysqladmin ping -h 127.0.0.1 -uroot -p"$MYSQL_ROOT_PASSWORD"
{{- end -}}
{{- end }}

{{/*
Database labels
*/}}
{{- define "xwiki.database.selectorLabels" -}}
app.kubernetes.io/name: {{ include "xwiki.database.type" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "xwiki.database.labels" -}}
{{ include "xwiki.database.selectorLabels" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ include "xwiki.chart" . }}
{{- end }}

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
    {{- else if include "xwiki.database.type" . }}
      name: {{ include "xwiki.database.fullname" . | quote }}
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
  {{- else if include "xwiki.database.type" . }}
{{ include "xwiki.database.image" . }}
  {{- end }}
{{- end }}

{{/*
Command for the database init container: it succeeds once XWiki can log in to its database over the network, which the
official images only allow after running their initialization scripts. Empty when the type of the database is unknown.
*/}}
{{- define "xwiki.initContainer.database.command" -}}
  {{- $port := include "xwiki.externalDB.port" . }}
  {{- $type := include "xwiki.database.type" . | default .Values.externalDB.type }}
  {{- if .Values.initContainers.database.command }}
{{ .Values.initContainers.database.command }}
  {{- else if or (eq $type "mariadb") (eq $type "mysql") }}
MYSQL_PWD="$DB_PASSWORD" {{ $type }} -h "$DB_HOST"
{{- if $port }} -P "$DB_PORT"{{ end }} -u "$DB_USER" -N -B -e "SELECT 1" "$DB_DATABASE"
  {{- else if eq $type "postgresql" }}
PGPASSWORD="$DB_PASSWORD" psql -h "$DB_HOST"
{{- if $port }} -p "$DB_PORT"{{ end }} -U "$DB_USER" -d "$DB_DATABASE" -X -w -t -A -c "SELECT 1"
  {{- end }}
{{- end }}

{{/*
Whether an init container waiting for a service is enabled: .enabled when set (true or false), otherwise .default, which
says whether the chart deploys that service (returns "true" or "")
*/}}
{{- define "xwiki.initContainer.isEnabled" -}}
{{- if or (kindIs "invalid" .enabled) (eq (toString .enabled) "") -}}
{{- if .default -}}true{{- end -}}
{{- else if .enabled -}}
true
{{- end -}}
{{- end }}

{{/*
Whether an init container waits for the database: initContainers.database.enabled when set, otherwise only for the
database deployed by the chart (returns "true" or "")
*/}}
{{- define "xwiki.initContainer.database.enabled" -}}
{{- $enabled := .Values.initContainers.database.enabled -}}
{{- include "xwiki.initContainer.isEnabled" (dict "enabled" $enabled "default" (include "xwiki.database.type" .)) -}}
{{- end }}

{{/*
Whether an init container waits for Solr: initContainers.solr.enabled when set, otherwise only for the Solr deployed by
the chart (returns "true" or "")
*/}}
{{- define "xwiki.initContainer.solr.enabled" -}}
{{- $enabled := .Values.initContainers.solr.enabled -}}
{{- include "xwiki.initContainer.isEnabled" (dict "enabled" $enabled "default" .Values.solr.enabled) -}}
{{- end }}

{{/*
Environment variable SOLR_BASEURL of the init container waiting for Solr, with the URL that XWiki uses: the last one set
by the entrypoint. It is read from the Secret that contains it when it is set in customConfigsSecrets. Empty when there
is no URL.
*/}}
{{- define "xwiki.initContainer.solr.baseURL" -}}
{{- $property := "solr.remote.baseURL" -}}
{{- $configs := get (.Values.customConfigs | default dict) "xwiki.properties" | default dict -}}
{{- $secrets := get (.Values.customConfigsSecrets | default dict) "xwiki.properties" | default dict -}}
{{- if get $secrets $property -}}
{{- $entry := get $secrets $property -}}
- name: SOLR_BASEURL
  valueFrom:
    secretKeyRef:
      {{- if include "xwiki.secretEntry.isExternal" $entry }}
      name: {{ $entry.secret.name | quote }}
      key: {{ $entry.secret.key | quote }}
      {{- else }}
      name: {{ include "xwiki.fullname" . | quote }}
      key: {{ regexReplaceAll "\\W+" $property "_" | quote }}
      {{- end }}
{{- else if get $configs $property -}}
- name: SOLR_BASEURL
  value: {{ get $configs $property | quote }}
{{- else if .Values.solr.enabled -}}
- name: SOLR_BASEURL
  valueFrom:
    configMapKeyRef:
      name: {{ include "xwiki.fullname" . }}
      key: SOLR_BASEURL
{{- end -}}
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
Volume mounts of the permanent directory. In a cluster, the directory of the attachments is the one of the shared
volume. The container runtime creates the missing mount points as root, so "store" is also mounted from the volume of
the node: Kubernetes creates it with the permissions of the volume, and XWiki can write in it without running as root.
*/}}
{{- define "xwiki.dataVolumeMounts" -}}
- name: xwiki-data
  mountPath: /usr/local/xwiki/data
{{- if include "xwiki.persistence.shared" . }}
- name: xwiki-data
  mountPath: {{ include "xwiki.attachments.directory" . | dir }}
  subPath: store
- name: xwiki-shared
  mountPath: {{ include "xwiki.attachments.directory" . }}
  subPath: store/file
{{- end }}
{{- end -}}

{{/*
Volume mounts used by the main XWiki container. Reused by extra init
containers so they see the same data/config/entrypoint volumes (including
any user-defined extraVolumeMounts).
*/}}
{{- define "xwiki.volumeMounts" -}}
{{ include "xwiki.dataVolumeMounts" . }}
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
since only the owner and the group of the files they produce can read them, so
its security context is used when defined. Otherwise, they run as the user of
the XWiki image, or the one of the pod security context, with the rest of the
volumePermissions security context.
*/}}
{{- define "xwiki.initContainer.securityContext" -}}
{{- if .Values.containerSecurityContext.enabled -}}
{{- omit .Values.containerSecurityContext "enabled" | toYaml -}}
{{- else if .Values.volumePermissions.containerSecurityContext.enabled -}}
{{- /* Those containers never change file ownership, so neither the root user nor
       the capabilities needed by the xwiki-data-permissions container are given
       to them. */ -}}
{{- $fallback := omit .Values.volumePermissions.containerSecurityContext
      "enabled" "capabilities" "runAsUser" "runAsGroup" -}}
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
        # The files written by a previous run of this container are read-only
        rm -rf /entrypoint/start.sh /entrypoint/values
        cp /secrets/entrypoint /entrypoint/start.sh
        chmod 0550 /entrypoint/start.sh
      {{- with include "xwiki.secretEntries.names" . }}
        # Write the value of each entry of javaOptsSecrets and customConfigsSecrets unchanged in its own file, read by
        # start.sh. printf is built in the shell: the values are never in the arguments of a process.
        mkdir /entrypoint/values
        {{- range splitList " " . }}
        printf '%s' "${{ . }}" > /entrypoint/values/{{ . }}
        {{- end }}
        chmod 0440 /entrypoint/values/*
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
    {{- include "xwiki.dataVolumeMounts" . | nindent 4 }}
  {{- end }}
  {{- if include "xwiki.initContainer.database.enabled" . }}
- name: wait-for-db
  {{- if .Values.initContainers.database.containerSecurityContext.enabled }}
  securityContext:
    {{- omit .Values.initContainers.database.containerSecurityContext "enabled" | toYaml | nindent 4 }}
  {{- else if .Values.containerSecurityContext.enabled }}
  securityContext:
    {{- omit .Values.containerSecurityContext "enabled" | toYaml | nindent 4 }}
  {{- end }}
  resources:
    {{- toYaml .Values.resources | nindent 4 }}
  env:
    {{- include "xwiki.database.env" . | nindent 4 }}
    - name: CHECK_DB
      value: {{ include "xwiki.initContainer.database.command" . | trim | quote }}
    - name: DB_CHECK_RETRIES
      value: {{ .Values.initContainers.database.retries | default 120 | quote }}
    - name: DB_CHECK_INTERVAL
      value: {{ .Values.initContainers.database.retryInterval | default 5 | quote }}
    - name: DB_CHECK_TIMEOUT
      value: {{ .Values.initContainers.database.timeout | default 5 | quote }}
  image: {{ include "xwiki.initContainer.database.image" . | trim | quote }}
  command:
    - /bin/sh
    - -c
  args:
    - |
      echo "Starting init container: wait-for-db"
      for i in $(seq 1 "${DB_CHECK_RETRIES:-120}"); do
        if timeout "${DB_CHECK_TIMEOUT:-5}" sh -c "$CHECK_DB"; then
          echo "Database is ready!"
          echo "Finished init container: wait-for-db"
          exit 0
        fi
        echo "Waiting for database... (attempt $i)"
        sleep "${DB_CHECK_INTERVAL:-5}"
      done
      echo "Database is not ready!"
      echo "Finished init container: wait-for-db"
      exit 1
  {{- end }}
  {{- if include "xwiki.initContainer.solr.enabled" . }}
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
      for i in $(seq 1 "${SOLR_CHECK_RETRIES:-120}"); do
        # XWiki does the same request when it starts, and needs the version of Solr
        if curl --silent --show-error --fail --max-time "${SOLR_CHECK_TIMEOUT:-5}" \
            "${SOLR_BASEURL%/}/admin/info/system?wt=json&indent=on" | grep '"solr-impl-version"'; then
          echo "Solr is ready!"
          echo "Finished init container: wait-for-solr"
          exit 0
        fi
        echo "Waiting for Solr... (attempt $i)"
        sleep "${SOLR_CHECK_INTERVAL:-5}"
      done
      echo "Solr is not ready!"
      echo "Finished init container: wait-for-solr"
      exit 1
  {{- if .Values.initContainers.solr.containerSecurityContext.enabled }}
  securityContext:
    {{- omit .Values.initContainers.solr.containerSecurityContext "enabled" | toYaml | nindent 4 }}
  {{- else if .Values.containerSecurityContext.enabled }}
  securityContext:
    {{- omit .Values.containerSecurityContext "enabled" | toYaml | nindent 4 }}
  {{- end }}
  {{- if .Values.initContainers.solr.resources }}
  resources:
    {{- toYaml .Values.initContainers.solr.resources | nindent 4 }}
  {{- else }}
  resources:
    {{- toYaml .Values.resources | nindent 4 }}
  {{- end }}
  env:
    {{- include "xwiki.initContainer.solr.baseURL" . | nindent 4 }}
    - name: SOLR_CHECK_RETRIES
      value: {{ .Values.initContainers.solr.retries | default 120 | quote }}
    - name: SOLR_CHECK_INTERVAL
      value: {{ .Values.initContainers.solr.retryInterval | default 5 | quote }}
    - name: SOLR_CHECK_TIMEOUT
      value: {{ .Values.initContainers.solr.timeout | default 5 | quote }}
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
  {{- if ne (get $spec.securityContext "enabled" | toString) "false" }}
  securityContext:
    {{- omit $spec.securityContext "enabled" | toYaml | nindent 4 }}
  {{- end }}
  {{- else if $.Values.containerSecurityContext.enabled }}
  securityContext:
    {{- omit $.Values.containerSecurityContext "enabled" | toYaml | nindent 4 }}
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
Init container that copies the jar of the OpenTelemetry Java agent from its image to the opentelemetry-javaagent volume.
*/}}
{{- define "xwiki.opentelemetry.initContainer" -}}
{{- with .Values.opentelemetry.javaagent }}
- name: opentelemetry-javaagent
  {{- if .image.digest }}
  image: {{ printf "%s@%s" .image.repository .image.digest | quote }}
  {{- else }}
  image: {{ printf "%s:%s" .image.repository (toString .image.tag) | quote }}
  {{- end }}
  imagePullPolicy: {{ .image.pullPolicy }}
  command: ["cp", {{ .image.jarPath | quote }}, "/opentelemetry/javaagent.jar"]
  {{- with (include "xwiki.initContainer.securityContext" $) }}
  securityContext:
    {{- . | nindent 4 }}
  {{- end }}
  resources:
    {{- toYaml $.Values.resources | nindent 4 }}
  volumeMounts:
    - name: opentelemetry-javaagent
      mountPath: /opentelemetry
{{- end }}
{{- end -}}

{{/*
Environment variables that the chart sets for the OpenTelemetry Java agent in the XWiki container. The ones of
extraEnvVars replace them: see xwiki.extraEnv.
*/}}
{{- define "xwiki.opentelemetry.env" -}}
{{- $agent := .Values.opentelemetry.javaagent -}}
{{- $fullName := include "xwiki.fullname" . -}}
{{- /* XWiki names the thread of each request after its URL, with its query string */}}
- name: OTEL_JAVAAGENT_ADD_THREAD_DETAILS
  value: "false"
{{- /* XWiki ships the OpenTelemetry API, which MySQL Connector/J and the Elasticsearch client use to make their own
  spans as soon as the agent is there: Connector/J makes several times as many spans as the JDBC instrumentation of
  the agent, with the name of the thread, so with the URL of the request. The agent already traces both libraries. */}}
- name: OTEL_INSTRUMENTATION_OPENTELEMETRY_API_ENABLED
  value: "false"
{{- /* The list of the agent, and the parameters of XWiki that carry secrets: the CSRF token, the codes of the links
  to reset a password and to validate an account, and the password of a login sent with GET */}}
- name: OTEL_INSTRUMENTATION_SANITIZATION_URL_EXPERIMENTAL_SENSITIVE_QUERY_PARAMETERS
  value: "AWSAccessKeyId,Signature,sig,X-Goog-Signature,form_token,v,validkey,j_password"
{{- with $agent.endpoint }}
- name: OTEL_EXPORTER_OTLP_ENDPOINT
  value: {{ . | quote }}
{{- end }}
{{- with $agent.protocol }}
- name: OTEL_EXPORTER_OTLP_PROTOCOL
  value: {{ . | quote }}
{{- end }}
- name: OTEL_K8S_POD_NAME
  valueFrom:
    fieldRef:
      fieldPath: metadata.name
- name: OTEL_K8S_NODE_NAME
  valueFrom:
    fieldRef:
      fieldPath: spec.nodeName
{{- /* Not OTEL_SERVICE_NAME, which makes the embedded Solr look for a tracer it does not have (ERROR in the log) */}}
{{- $attributes := list
  (printf "service.name=%s" ($agent.serviceName | default $fullName))
  (printf "k8s.namespace.name=%s" .Release.Namespace)
  "k8s.pod.name=$(OTEL_K8S_POD_NAME)"
  "k8s.node.name=$(OTEL_K8S_NODE_NAME)"
  (printf "k8s.container.name=%s" .Chart.Name)
  (printf "k8s.%s.name=%s" (ternary "statefulset" "deployment" .Values.workloadStateful) $fullName)
  (printf "service.instance.id=%s.$(OTEL_K8S_POD_NAME).%s" .Release.Namespace .Chart.Name) -}}
{{- $image := include "xwiki.imageName" . -}}
{{- if regexMatch ":[^:/]+$" $image }}
{{- $attributes = append $attributes (printf "service.version=%s" (regexReplaceAll "^.*:" $image "")) -}}
{{- end }}
{{- range $key, $value := $agent.resourceAttributes }}
{{- $attributes = append $attributes (printf "%s=%v" $key $value) -}}
{{- end }}
- name: OTEL_RESOURCE_ATTRIBUTES
  value: {{ join "," $attributes | quote }}
{{- end -}}

{{/*
Environment variables of the OpenTelemetry Java agent, then the ones of extraEnvVars, in the XWiki container. A variable
of extraEnvVars replaces the one of the agent with the same name, so that the name is not defined twice.
Kubernetes only expands $(NAME) when NAME is defined before:
- the variables of extraEnvVars keep their order, after the ones of the agent
- OTEL_RESOURCE_ATTRIBUTES comes after the variables of extraEnvVars that replace the ones it uses
*/}}
{{- define "xwiki.extraEnv" -}}
{{- $names := list -}}
{{- /* Number of variables of extraEnvVars that OTEL_RESOURCE_ATTRIBUTES must follow */ -}}
{{- $position := 0 -}}
{{- range $index, $var := .Values.extraEnvVars -}}
{{- $names = append $names $var.name -}}
{{- if has $var.name (list "OTEL_K8S_POD_NAME" "OTEL_K8S_NODE_NAME") -}}
{{- $position = add1 $index -}}
{{- end -}}
{{- end -}}
{{- $env := list -}}
{{- $attributes := list -}}
{{- if .Values.opentelemetry.javaagent.enabled -}}
{{- range $var := include "xwiki.opentelemetry.env" . | fromYamlArray -}}
{{- if not (has $var.name $names) -}}
{{- if and $position (eq $var.name "OTEL_RESOURCE_ATTRIBUTES") -}}
{{- $attributes = list $var -}}
{{- else -}}
{{- $env = append $env $var -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- range $index, $var := .Values.extraEnvVars -}}
{{- $env = append $env $var -}}
{{- if eq (int $position) (int (add1 $index)) -}}
{{- $env = concat $env $attributes -}}
{{- end -}}
{{- end -}}
{{- range $env }}
- name: {{ .name }}
  {{- if hasKey . "valueFrom" }}
  valueFrom: {{- toYaml .valueFrom | nindent 4 }}
  {{- else }}
  value: {{ .value | quote }}
  {{- end }}
{{- end }}
{{- end -}}

{{/*
JGroups discovery used by the XWiki cluster: dnsPing, kubePing or tcpPing.
*/}}
{{- define "xwiki.jgroups.discovery" -}}
{{- $discovery := .Values.cluster.jgroups.discovery | default "dnsPing" -}}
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
        labels="app.kubernetes.io/instance={{ .Release.Name }},app.kubernetes.io/name={{ include "xwiki.name" . }}"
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
Rejects the settings that cannot give a working XWiki: all the messages are shown at once. They have the same form:
"<settings> is not supported: <reason>. <what to change>."
*/}}
{{- define "xwiki.validate" -}}
{{- $errors := list -}}
{{- if .Values.cluster.enabled -}}
{{- if not .Values.workloadStateful -}}
{{- $errors = append $errors (print "cluster.enabled=true is not supported with workloadStateful=false: only a "
  "StatefulSet can give each XWiki cluster node its own volume. Set workloadStateful=true.") -}}
{{- end -}}
{{- $properties := get (.Values.customConfigs | default dict) "xwiki.properties" | default dict -}}
{{- if not (or .Values.solr.enabled (eq (toString (get $properties "solr.type")) "remote")) -}}
{{- $errors = append $errors (print "cluster.enabled=true is not supported with the embedded Solr: each XWiki cluster "
  "node would keep its own notifications, activity stream and ratings. Set solr.enabled=true, or set solr.type to "
  "remote and solr.remote.baseURL in customConfigs (xwiki.properties) to use an external Solr.") -}}
{{- end -}}
{{- if not .Values.overrideDataConfigs -}}
{{- $errors = append $errors (print "overrideDataConfigs=false is not supported with cluster.enabled=true: each XWiki "
  "cluster node would use the old configuration files of its volume instead of the cluster settings. Set "
  "overrideDataConfigs=true.") -}}
{{- end -}}
{{- if eq (toString (get .Values.persistence "perPodVolumes")) "false" -}}
{{- $errors = append $errors (print "persistence.perPodVolumes=false is not supported with cluster.enabled=true: each "
  "XWiki cluster node has its own volume and shares only the attachments. Remove persistence.perPodVolumes, and see "
  "persistence.shared.") -}}
{{- end -}}
{{- if and .Values.persistence.enabled (or .Values.persistence.existingClaim .Values.persistence.customVolume) -}}
{{- $errors = append $errors (print "persistence.existingClaim or persistence.customVolume is not supported with "
  "cluster.enabled=true: the XWiki cluster nodes would share the whole permanent directory. Use "
  "persistence.shared.existingClaim or persistence.shared.customVolume to share only the attachments.") -}}
{{- end -}}
{{- else if gt (int .Values.cluster.replicas) 1 -}}
{{- $errors = append $errors (print "cluster.replicas above 1 is not supported with cluster.enabled=false: the XWiki "
  "nodes would not tell each other about their changes and would show outdated content. Set cluster.enabled=true, or "
  "cluster.replicas=1.") -}}
{{- end -}}
{{- if .Values.autoscaling.enabled -}}
{{- $errors = append $errors (print "autoscaling.enabled=true is not supported: the number of XWiki nodes cannot "
  "follow the load. Set autoscaling.enabled=false, and a fixed number of nodes with cluster.replicas.") -}}
{{- end -}}
{{- if include "xwiki.initContainer.database.enabled" . -}}
{{- if not (include "xwiki.initContainer.database.command" .) -}}
{{- $errors = append $errors (print "initContainers.database.enabled=true is not supported without a command to check "
  "the external database: set externalDB.type (mariadb, mysql or postgresql), or initContainers.database.command, or "
  "leave initContainers.database.enabled unset.") -}}
{{- end -}}
{{- if not (include "xwiki.initContainer.database.image" . | trim) -}}
{{- $errors = append $errors (print "initContainers.database.enabled=true is not supported without an image to check "
  "the external database: set initContainers.database.image to an image with its client (e.g. postgres:17), or leave "
  "initContainers.database.enabled unset.") -}}
{{- end -}}
{{- end -}}
{{- if and (include "xwiki.initContainer.solr.enabled" .) (not (include "xwiki.initContainer.solr.baseURL" .)) -}}
{{- $errors = append $errors (print "initContainers.solr.enabled=true is not supported without the URL of Solr: the "
  "init container would not know which server to wait for. Set solr.remote.baseURL in customConfigs or "
  "customConfigsSecrets (xwiki.properties), or leave initContainers.solr.enabled unset.") -}}
{{- end -}}
{{- range $value, $agent := dict "glowroot" .Values.glowroot "prometheus.javaagent" .Values.prometheus.javaagent -}}
{{- if and $agent.enabled (not $agent.sha256) -}}
{{- $errors = append $errors (print $value ".enabled=true is not supported without " $value ".sha256: the downloaded "
  "file would run in XWiki without a check. Set " $value ".sha256 to the SHA-256 of the file, or leave " $value
  ".enabled unset.") -}}
{{- else if and $agent.enabled (not (regexMatch "^[0-9a-fA-F]{64}$" (toString $agent.sha256))) -}}
{{- $errors = append $errors (print $value ".sha256 is not a SHA-256: the downloaded file could not be checked. Set "
  "the 64 hexadecimal characters of the hash of the file.") -}}
{{- end -}}
{{- end -}}
{{- with include "xwiki.trustedCertificates.errors" . -}}
{{- $errors = concat $errors (splitList "\n" .) -}}
{{- end -}}
{{- if $errors -}}
{{- fail (printf "\n%s" (join "\n" $errors)) -}}
{{- end -}}
{{- end }}

{{/*
Warnings about settings that are accepted but cannot give a properly working XWiki, one per line. They are shown in the
notes of the release and in the log of the XWiki container, since GitOps tools do not show the notes.
They are printed by a shell script, between single quotes: don't use that character.
*/}}
{{- define "xwiki.warnings" -}}
{{- $warnings := list -}}
{{- if .Values.cluster.enabled -}}
{{- if not (regexMatch "^[0-9]+\\.[0-9]+\\.[0-9]+" (toString .Values.image.tag)) -}}
{{- $message := "image.tag is not a full version (e.g. 18.4.5-postgres-tomcat)" -}}
{{- $warnings = append $warnings (printf "%s: the cluster nodes can run different versions of XWiki." $message) -}}
{{- end -}}
{{- if and .Values.ingress.enabled (ne (toString (get (.Values.ingress.annotations | default dict) "nginx.ingress.kubernetes.io/affinity")) "cookie") -}}
{{- $warnings = append $warnings "The Ingress does not set the cookie affinity of ingress-nginx. Make sure that your ingress controller sends each visitor to the same XWiki node." -}}
{{- end -}}
{{- if not (or .Values.persistence.enabled (include "xwiki.attachments.isConfigured" .)) -}}
{{- $warnings = append $warnings "persistence.enabled=false without a shared attachment store (store.file.directory or S3) in customConfigs: each node only has the attachments uploaded to it." -}}
{{- end -}}
{{- end -}}
{{- if .Values.podDisruptionBudget.enabled -}}
{{- $minAvailable := toString .Values.podDisruptionBudget.minAvailable -}}
{{- if or (eq $minAvailable "100%") (and (regexMatch "^[0-9]+$" $minAvailable) (ge (int $minAvailable) (int .Values.cluster.replicas)) (gt (int $minAvailable) 0)) -}}
{{- $warnings = append $warnings "podDisruptionBudget.minAvailable is not below cluster.replicas: draining a Kubernetes node that runs XWiki is blocked." -}}
{{- end -}}
{{- end -}}
{{- if .Values.opentelemetry.javaagent.enabled -}}
{{- $env := dict -}}
{{- range .Values.extraEnvVars -}}
{{- $_ := set $env .name (toString (.value | default "")) -}}
{{- end -}}
{{- $endpoints := list "OTEL_EXPORTER_OTLP_ENDPOINT" "OTEL_EXPORTER_OTLP_TRACES_ENDPOINT"
  "OTEL_EXPORTER_OTLP_METRICS_ENDPOINT" "OTEL_EXPORTER_OTLP_LOGS_ENDPOINT" "OTEL_JAVAAGENT_CONFIGURATION_FILE" -}}
{{- $endpoint := .Values.opentelemetry.javaagent.endpoint -}}
{{- range $endpoints -}}
{{- if hasKey $env . -}}
{{- $endpoint = . -}}
{{- end -}}
{{- end -}}
{{- if not $endpoint -}}
{{- $warnings = append $warnings (print "opentelemetry.javaagent.endpoint is empty: the OpenTelemetry agent sends to "
  "http://localhost:4318, where there is usually no collector.") -}}
{{- end -}}
{{- if and .Values.prometheus.javaagent.enabled (ne (get $env "OTEL_METRICS_EXPORTER") "none")
  (ne (get $env "OTEL_INSTRUMENTATION_RUNTIME_TELEMETRY_ENABLED") "false") -}}
{{- $warnings = append $warnings (print "opentelemetry.javaagent and prometheus.javaagent both export the JVM metrics: "
  "set OTEL_INSTRUMENTATION_RUNTIME_TELEMETRY_ENABLED to false in extraEnvVars to keep only the ones of the JMX "
  "exporter.") -}}
{{- end -}}
{{- end -}}
{{- join "\n" $warnings -}}
{{- end -}}

{{/*
Whether XWiki starts with at least one Java agent (returns "true" or "")
*/}}
{{- define "xwiki.javaAgents.enabled" -}}
{{- if or .Values.customJavaAgent .Values.glowroot.enabled .Values.prometheus.javaagent.enabled
  .Values.opentelemetry.javaagent.enabled -}}true{{- end -}}
{{- end }}

{{/*
Name of the resources running the migrations
*/}}
{{- define "xwiki.migrations.fullname" -}}
{{- printf "%s-migrations" (include "xwiki.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Whether the migrations run: migrations.enabled when set, otherwise only when the chart deploys a resource that they may
have to migrate, or when mysql.enabled is unset (see files/migrations/0000-database-selection.sh) (returns "true" or "")
*/}}
{{- define "xwiki.migrations.enabled" -}}
{{- $enabled := .Values.migrations.enabled -}}
{{- if or (kindIs "invalid" $enabled) (and (kindIs "string" $enabled) (eq $enabled "")) -}}
{{- $database := or (include "xwiki.database.type" .) (include "xwiki.database.mysql.isUnset" .) -}}
{{- if or $database .Values.cluster.enabled .Values.solr.enabled (not .Values.workloadStateful) -}}true{{- end -}}
{{- else if $enabled -}}
true
{{- end -}}
{{- end }}

{{/*
Labels of the resources running the migrations
*/}}
{{- define "xwiki.migrations.labels" -}}
{{ include "xwiki.labels" . }}
app.kubernetes.io/component: migrations
{{- end }}

{{/*
Labels of the pods of the migrations: not the labels of XWiki, which its Services, its PodDisruptionBudget, its
PodMonitor and the discovery of the cluster nodes (KUBE_PING) select
*/}}
{{- define "xwiki.migrations.podLabels" -}}
app.kubernetes.io/name: migrations
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: migrations
{{- end }}

{{/*
Annotations making a resource a hook, pre-upgrade by default
Usage: {{ include "xwiki.migrations.hookAnnotations" (dict "weight" 0 "hook" "pre-install,pre-upgrade") }}
*/}}
{{- define "xwiki.migrations.hookAnnotations" -}}
helm.sh/hook: {{ .hook | default "pre-upgrade" }}
helm.sh/hook-weight: {{ .weight | quote }}
helm.sh/hook-delete-policy: before-hook-creation,hook-succeeded
{{- end }}

{{/*
Image of the job running the migrations
*/}}
{{- define "xwiki.migrations.image" -}}
{{- with .Values.migrations.image -}}
{{- $name := ternary (printf "%s/%s" .registry .repository) .repository (ne (.registry | default "") "") -}}
{{- if .digest -}}
{{- printf "%s@%s" $name .digest -}}
{{- else -}}
{{- printf "%s:%s" $name (.tag | toString) -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Scheduling and image pull settings of the pods of the migrations
*/}}
{{- define "xwiki.migrations.podSpec" -}}
{{- with .Values.imagePullSecrets }}
imagePullSecrets:
{{- range . }}
  - name: {{ . | quote }}
{{- end }}
{{- end }}
{{- with .Values.migrations.nodeSelector }}
nodeSelector:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.migrations.tolerations }}
tolerations:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end }}

{{/*
Template of the pods of the migrations running a script in the image of the database, as root (e.g. to change the owner
of the files), with the volume of the database mounted on /volume. See run_pod in files/migrations/lib.sh.
*/}}
{{- define "xwiki.migrations.databasePod" -}}
{{- $type := include "xwiki.database.type" . -}}
{{- $db := index .Values $type -}}
{{- $securityContext := $db.containerSecurityContext | default dict -}}
{{- $isPostgresql := eq $type "postgresql" -}}
apiVersion: v1
kind: Pod
metadata:
  name: __NAME__
  labels:
    {{- include "xwiki.migrations.podLabels" . | nindent 4 }}
spec:
  restartPolicy: Never
  {{- include "xwiki.migrations.podSpec" . | nindent 2 }}
  containers:
    - name: migration
      image: {{ include "xwiki.database.image" . | quote }}
      imagePullPolicy: {{ $db.image.pullPolicy }}
      command: ["/bin/sh", "/migrations/__SCRIPT__"]
      env:
        - name: DB_TYPE
          value: {{ $type | quote }}
        - name: DB_UID
          value: {{ $securityContext.runAsUser | default 999 | quote }}
        - name: DB_GID
          value: {{ $securityContext.runAsGroup | default ($db.podSecurityContext | default dict).fsGroup | default 999 | quote }}
        {{- if $isPostgresql }}
        - name: DB_MAJOR
          value: {{ include "xwiki.postgresql.major" . | quote }}
        {{- end }}
      securityContext:
        runAsUser: 0
        runAsNonRoot: false
        allowPrivilegeEscalation: false
        capabilities:
          drop:
            - ALL
          add:
            # To change the owner of the files, to run commands as the user of the database and to install the binaries
            # of the previous major version of PostgreSQL (pg_upgrade)
            - CHOWN
            - DAC_OVERRIDE
            - FOWNER
            - FSETID
            - SETUID
            - SETGID
        seccompProfile:
          type: RuntimeDefault
      {{- with .Values.migrations.resources }}
      resources:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      volumeMounts:
        - name: volume
          mountPath: /volume
          {{- with $db.persistence.subPath }}
          subPath: {{ . }}
          {{- end }}
        - name: migrations
          mountPath: /migrations
  volumes:
    - name: volume
      persistentVolumeClaim:
        claimName: __CLAIM__
    - name: migrations
      configMap:
        name: {{ include "xwiki.migrations.fullname" . }}
{{- end }}

{{/*
Claim of the volume of a XWiki cluster node, identical to the one that the StatefulSet creates from its
volumeClaimTemplates (with the labels of its selector). It is annotated as not filled yet, see
files/migrations/0004-xwiki-node-volumes.sh.
*/}}
{{- define "xwiki.migrations.nodeClaim" -}}
{{- $metadata := include "xwiki.persistence.claimMetadata" . | fromYaml -}}
{{- $labels := merge (include "xwiki.selectorLabels" . | fromYaml) ($metadata.labels | default dict) -}}
{{- $pending := dict "xwiki.org/migration-xwiki-node-volume" "pending" -}}
{{- $annotations := merge $pending ($metadata.annotations | default dict) -}}
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: __CLAIM__
  labels:
    {{- toYaml $labels | nindent 4 }}
  annotations:
    {{- toYaml $annotations | nindent 4 }}
spec:
  {{- include "xwiki.persistence.claimSpec" (dict "persistence" .Values.persistence "context" .) | nindent 2 }}
{{- end }}

{{/*
Template of the pods of the migrations filling the volume of a XWiki cluster node (mounted on /volume) from the volume
that the nodes shared (mounted on /shared). It is scheduled like XWiki, since a volume can be created where its first
pod runs. It runs as XWiki when XWiki doesn't run as root, otherwise as root to keep the owner of the files. See run_pod
in files/migrations/lib.sh.
*/}}
{{- define "xwiki.migrations.xwikiPod" -}}
apiVersion: v1
kind: Pod
metadata:
  name: __NAME__
  labels:
    {{- include "xwiki.migrations.podLabels" . | nindent 4 }}
spec:
  restartPolicy: Never
  {{- with .Values.imagePullSecrets }}
  imagePullSecrets:
  {{- range . }}
    - name: {{ . | quote }}
  {{- end }}
  {{- end }}
  {{- with .Values.nodeSelector }}
  nodeSelector:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- with (.Values.affinity | default dict).nodeAffinity }}
  affinity:
    nodeAffinity:
      {{- toYaml . | nindent 6 }}
  {{- end }}
  {{- with .Values.tolerations }}
  tolerations:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- if .Values.securityContext.enabled }}
  securityContext:
    {{- omit .Values.securityContext "enabled" | toYaml | nindent 4 }}
  {{- end }}
  containers:
    - name: migration
      image: {{ include "xwiki.migrations.image" . | quote }}
      imagePullPolicy: {{ .Values.migrations.image.pullPolicy }}
      command: ["/bin/sh", "/migrations/__SCRIPT__"]
      securityContext:
        {{- if and .Values.containerSecurityContext.enabled (not .Values.volumePermissions.enabled) }}
        {{- omit .Values.containerSecurityContext "enabled" | toYaml | nindent 8 }}
        {{- else }}
        runAsUser: 0
        runAsNonRoot: false
        allowPrivilegeEscalation: false
        capabilities:
          drop:
            - ALL
          add:
            # To read all the files and to keep their owner and permissions
            - CHOWN
            - DAC_OVERRIDE
            - FOWNER
            - FSETID
        seccompProfile:
          type: RuntimeDefault
        {{- end }}
      {{- with .Values.migrations.resources }}
      resources:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      volumeMounts:
        - name: shared
          mountPath: /shared
          readOnly: true
        - name: volume
          mountPath: /volume
        - name: migrations
          mountPath: /migrations
  volumes:
    - name: shared
      {{- include "xwiki.persistence.sharedVolume" . | nindent 6 }}
    - name: volume
      persistentVolumeClaim:
        claimName: __CLAIM__
    - name: migrations
      configMap:
        name: {{ include "xwiki.migrations.fullname" . }}
{{- end }}
