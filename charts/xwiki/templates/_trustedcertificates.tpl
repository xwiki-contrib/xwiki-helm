{{/*
Whether XWiki uses the truststore built from trustedCertificates.sources
*/}}
{{- define "xwiki.trustedCertificates.enabled" -}}
{{- if (.Values.trustedCertificates).sources -}}
true
{{- end -}}
{{- end -}}

{{/*
Path of the truststore built by the init container xwiki-trusted-certificates, in the XWiki container
*/}}
{{- define "xwiki.trustedCertificates.trustStore" -}}
/trusted-certificates/truststore.p12
{{- end -}}

{{/*
Errors of the trustedCertificates settings, one per line, in the form of xwiki.validate
*/}}
{{- define "xwiki.trustedCertificates.errors" -}}
{{- $errors := list -}}
{{- $settings := .Values.trustedCertificates | default dict -}}
{{- $mode := toString ($settings.mode | default "append") -}}
{{- if not (has $mode (list "append" "replace")) -}}
{{- $errors = append $errors (printf "trustedCertificates.mode=%s is not supported: XWiki would not know which %s"
  $mode "certificate authorities to trust. Set trustedCertificates.mode to append or replace.") -}}
{{- else if and (eq $mode "replace") (not $settings.sources) -}}
{{- $errors = append $errors (print "trustedCertificates.mode=replace is not supported without "
  "trustedCertificates.sources: XWiki would trust no certificate authority, and could not connect to any HTTPS "
  "server. Add the certificates to trust to trustedCertificates.sources, or set trustedCertificates.mode=append.") -}}
{{- end -}}
{{- range $index, $source := $settings.sources -}}
{{- $name := printf "trustedCertificates.sources[%d]" $index -}}
{{- if not (kindIs "map" $source) -}}
{{- $errors = append $errors (printf "%s is not supported without secret, configMap or file: %s" $name
  "XWiki would not know where to read the certificates. Set secret or configMap and key, or file.") -}}
{{- else -}}
{{- $origins := list -}}
{{- range $field := list "secret" "configMap" "file" -}}
{{- if get $source $field -}}
{{- $origins = append $origins $field -}}
{{- end -}}
{{- end -}}
{{- if gt (len $origins) 1 -}}
{{- $both := ternary "secret, configMap and file" (join " and " $origins) (eq (len $origins) 3) -}}
{{- $errors = append $errors (printf "%s is not supported with %s: %s" $name $both
  "a source is read from a single Secret, ConfigMap or file. Keep only one of them, or add another source.") -}}
{{- else if not $origins -}}
{{- $errors = append $errors (printf "%s is not supported without secret, configMap or file: %s" $name
  "XWiki would not know where to read the certificates. Set secret or configMap and key, or file.") -}}
{{- else if $source.file -}}
{{- if $source.key -}}
{{- $errors = append $errors (printf "%s is not supported with both file and key: %s" $name
  "key is the entry of a Secret or ConfigMap. Remove key, and give the path of the certificates in file.") -}}
{{- end -}}
{{- if not (hasPrefix "/" (toString $source.file)) -}}
{{- $errors = append $errors (printf "%s.file=%s is not supported: %s" $name (toString $source.file)
  "the path must not depend on the working directory. Give an absolute path.") -}}
{{- end -}}
{{- if and $source.passwordKey (not $source.passwordSecret) -}}
{{- $errors = append $errors (printf "%s is not supported with file and passwordKey without passwordSecret: %s" $name
  "the password would be read from no Secret. Set passwordSecret, or give the password in passwordFile.") -}}
{{- end -}}
{{- else if not $source.key -}}
{{- $errors = append $errors (printf "%s is not supported without key: %s" $name
  "XWiki would not know which entry holds the certificates. Set key to the name of this entry.") -}}
{{- end -}}
{{- if $source.passwordFile -}}
{{- if or $source.passwordKey $source.passwordSecret -}}
{{- $errors = append $errors (printf "%s is not supported with both passwordFile and %s: %s" $name
  (ternary "passwordKey" "passwordSecret" (not (empty $source.passwordKey)))
  "the password is read from a single place. Keep passwordFile, or passwordKey with or without passwordSecret.") -}}
{{- end -}}
{{- if not (hasPrefix "/" (toString $source.passwordFile)) -}}
{{- $errors = append $errors (printf "%s.passwordFile=%s is not supported: %s" $name (toString $source.passwordFile)
  "the path must not depend on the working directory. Give an absolute path.") -}}
{{- end -}}
{{- else if and $source.passwordSecret (not $source.passwordKey) -}}
{{- $errors = append $errors (printf "%s is not supported with passwordSecret without passwordKey: %s" $name
  "XWiki would not know which entry of the Secret holds the password. Set passwordKey.") -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if $settings.sources -}}
{{- $message := print "is not supported with trustedCertificates.sources: Java uses a single truststore, the one "
  "built from trustedCertificates. Remove javax.net.ssl.trustStore, and add its certificates to "
  "trustedCertificates.sources." -}}
{{- range .Values.javaOpts -}}
{{- if contains "-Djavax.net.ssl.trustStore=" (toString .) -}}
{{- $errors = append $errors (printf "javax.net.ssl.trustStore in javaOpts %s" $message) -}}
{{- end -}}
{{- end -}}
{{- range $key, $value := .Values.javaOptsSecrets -}}
{{- if contains "-Djavax.net.ssl.trustStore=" (toString ($value | default dict).option) -}}
{{- $errors = append $errors (printf "javax.net.ssl.trustStore in javaOptsSecrets.%s %s" $key $message) -}}
{{- end -}}
{{- end -}}
{{- if hasKey (.Values.properties | default dict) "javax.net.ssl.trustStore" -}}
{{- $errors = append $errors (printf "javax.net.ssl.trustStore in properties %s" $message) -}}
{{- end -}}
{{- end -}}
{{- join "\n" $errors -}}
{{- end -}}

{{/*
Where the init container xwiki-trusted-certificates reads a source and its password, as JSON: description (for the
messages), file, passwordFile (empty without password), and whether the source and its password come from volumes of
the chart (sourceVolume, passwordVolume) or from files mounted by the user (usesFiles). Takes a dict with index and
source.
*/}}
{{- define "xwiki.trustedCertificates.source" -}}
{{- $index := .index -}}
{{- /* A source that is not a map is refused by xwiki.validate, which runs after the templates using this one */ -}}
{{- $source := ternary .source dict (kindIs "map" .source) -}}
{{- $result := dict "file" "" "passwordFile" "" "sourceVolume" false "passwordVolume" false "usesFiles" false -}}
{{- $description := "" -}}
{{- if $source.file -}}
{{- $description = printf "file %s" $source.file -}}
{{- $_ := set $result "file" (toString $source.file) -}}
{{- $_ := set $result "usesFiles" true -}}
{{- else -}}
{{- $description = printf "%s %s, key %s" (ternary "Secret" "ConfigMap" (not (empty $source.secret)))
  ($source.secret | default $source.configMap) $source.key -}}
{{- $_ := set $result "file" (printf "/trusted-certificate-sources/%d/certificates" $index) -}}
{{- $_ := set $result "sourceVolume" true -}}
{{- end -}}
{{- if $source.passwordFile -}}
{{- $description = printf "%s, passwordFile %s" $description $source.passwordFile -}}
{{- $_ := set $result "passwordFile" (toString $source.passwordFile) -}}
{{- $_ := set $result "usesFiles" true -}}
{{- else if and $source.passwordKey $source.passwordSecret -}}
{{- $description = printf "%s, passwordSecret %s, passwordKey %s" $description $source.passwordSecret
  $source.passwordKey -}}
{{- $_ := set $result "passwordFile" (printf "/trusted-certificate-passwords/%d/password" $index) -}}
{{- $_ := set $result "passwordVolume" true -}}
{{- else if $source.passwordKey -}}
{{- $description = printf "%s, passwordKey %s" $description $source.passwordKey -}}
{{- $_ := set $result "passwordFile" (printf "/trusted-certificate-sources/%d/password" $index) -}}
{{- end -}}
{{- $_ := set $result "description" (printf "trustedCertificates.sources[%d] (%s)" $index $description) -}}
{{- toJson $result -}}
{{- end -}}

{{/*
Whether a source or a password of trustedCertificates.sources is a file mounted by the user
*/}}
{{- define "xwiki.trustedCertificates.usesFiles" -}}
{{- range $index, $source := .Values.trustedCertificates.sources -}}
{{- if (include "xwiki.trustedCertificates.source" (dict "index" $index "source" $source) | fromJson).usesFiles -}}
true
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Init container that builds the truststore of XWiki from trustedCertificates.sources. It is the only container that
mounts the Secrets and ConfigMaps of the sources and of their passwords: the XWiki container only reads the
truststore, which has no password since it only holds public certificates. It runs after extraInitContainers, and
mounts extraVolumeMounts when a source or a password is a file.
*/}}
{{- define "xwiki.trustedCertificates.initContainer" -}}
{{- if include "xwiki.trustedCertificates.enabled" . }}
- name: xwiki-trusted-certificates
  image: {{ include "xwiki.imageName" . }}
  imagePullPolicy: {{ .Values.image.pullPolicy }}
  command: ["/bin/sh", "-c"]
  args:
    - |
        {{- include "xwiki.initContainer.execLog" "xwiki-trusted-certificates" | nindent 8 }}
        # The files of a previous run of this container are replaced
        rm -rf /trusted-certificates/*
        WORK=/trusted-certificates/work
        STORE="$WORK/truststore.p12"
        mkdir "$WORK"
        # A PKCS12 truststore without password and without encryption, so that Java reads it without password.
        # keytool does not write to /tmp, which can be read-only.
        KEYTOOL="keytool -J-Duser.language=en -J-XX:-UsePerfData -J-Dkeystore.pkcs12.certProtectionAlgorithm=NONE"
        KEYTOOL="$KEYTOOL -J-Dkeystore.pkcs12.macAlgorithm=NONE"
        # Only keytool needs a password to write the truststore: this one protects nothing.
        STOREPASS=truststore
        fail() {
          echo >&2 "ERROR: $*"
          exit 1
        }
        # Adds to the truststore the certificates of a source: $1 describes it, $2 is its file and $3 the file of its
        # password, if it is a keystore. The password is given to keytool as a file, so that it is never in the
        # arguments of a process. keytool reads its first line, without the line break.
        add_source() {
          [ -f "$2" ] || fail "$1 is not found. Check that the Secret or ConfigMap and its key exist, or that the" \
            "file is mounted in the init container xwiki-trusted-certificates."
          rm -rf "$WORK/certificates"
          mkdir "$WORK/certificates"
          if [ -n "$3" ]; then
            [ -f "$3" ] || fail "$1: its password is not found. Check passwordKey and passwordSecret, or that" \
              "passwordFile is mounted in the init container xwiki-trusted-certificates."
            if ! $KEYTOOL -list -rfc -keystore "$2" -storepass:file "$3" > "$WORK/list" 2>&1; then
              fail "$1 cannot be read as a PKCS12 or JKS keystore with its password: $(cat "$WORK/list")"
            fi
            input="$WORK/list"
          else
            input="$2"
          fi
          # Write each certificate to its own file: keytool imports only the first certificate of a file. Only the
          # trusted certificate entries of a keystore are kept.
          count=$(awk -v dir="$WORK/certificates" -v keystore="${3:+true}" '
            /^Entry type:/ { trusted = ($3 == "trustedCertEntry") }
            /^-----BEGIN CERTIFICATE-----/ { if (!keystore || trusted) { n++; file = dir "/" n ".pem" } }
            file { print > file }
            /^-----END CERTIFICATE-----/ { if (file) close(file); file = "" }
            END { print n + 0 }' "$input")
          [ "$count" -gt 0 ] || fail "$1 contains no certificate: it must hold PEM certificates, or be a PKCS12" \
            "or JKS keystore with trusted certificates and a password."
          i=1
          while [ "$i" -le "$count" ]; do
            SOURCE_INDEX=$((SOURCE_INDEX + 1))
            if ! $KEYTOOL -importcert -noprompt -alias "trusted-certificate-$SOURCE_INDEX" -storetype PKCS12 \
                -file "$WORK/certificates/$i.pem" -keystore "$STORE" -storepass "$STOREPASS" > "$WORK/import" 2>&1; then
              fail "$1: its certificate $i cannot be read: $(cat "$WORK/import")"
            fi
            i=$((i + 1))
          done
          echo "Trusting $count certificate(s) of $1"
        }
        SOURCE_INDEX=0
        {{- if eq (toString .Values.trustedCertificates.mode) "replace" }}
        echo "Trusting only the certificates of trustedCertificates.sources (mode replace)"
        {{- else }}
        # Start from the certificate authorities trusted by Java by default. changeit is the default password of the
        # cacerts file of Java, which only holds public certificates.
        JAVA_HOME="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")}"
        CACERTS="$JAVA_HOME/lib/security/jssecacerts"
        [ -f "$CACERTS" ] || CACERTS="$JAVA_HOME/lib/security/cacerts"
        if ! $KEYTOOL -importkeystore -noprompt -srckeystore "$CACERTS" -srcstorepass changeit -destkeystore "$STORE" \
            -deststoretype PKCS12 -deststorepass "$STOREPASS" > "$WORK/import" 2>&1; then
          fail "the certificate authorities of Java ($CACERTS) cannot be read: $(cat "$WORK/import")"
        fi
        echo "Trusting the certificate authorities of Java (mode append)"
        {{- end }}
        {{- range $index, $source := .Values.trustedCertificates.sources }}
        {{- $paths := include "xwiki.trustedCertificates.source" (dict "index" $index "source" $source) | fromJson }}
        add_source {{ include "xwiki.shellQuote" $paths.description }} {{ include "xwiki.shellQuote" $paths.file }}
          {{- printf " %s" (include "xwiki.shellQuote" $paths.passwordFile) }}
        {{- end }}
        mv "$STORE" /trusted-certificates/truststore.p12
        # Readable by the user of the XWiki container, whatever the user of this container
        chmod 0444 /trusted-certificates/truststore.p12
        rm -rf "$WORK"
        # Check that the truststore is read without password, as Java does
        $KEYTOOL -list -keystore /trusted-certificates/truststore.p12 < /dev/null | grep '^Your keystore contains' \
          || fail "the truststore cannot be read without password."
  {{- with (include "xwiki.initContainer.securityContext" .) }}
  securityContext:
    {{- . | nindent 4 }}
  {{- end }}
  resources:
    {{- toYaml .Values.resources | nindent 4 }}
  volumeMounts:
    - name: trusted-certificates
      mountPath: /trusted-certificates
    {{- range $index, $source := .Values.trustedCertificates.sources }}
    {{- $paths := include "xwiki.trustedCertificates.source" (dict "index" $index "source" $source) | fromJson }}
    {{- if $paths.sourceVolume }}
    - name: trusted-certificates-{{ $index }}
      mountPath: /trusted-certificate-sources/{{ $index }}
      readOnly: true
    {{- end }}
    {{- if $paths.passwordVolume }}
    - name: trusted-certificates-{{ $index }}-password
      mountPath: /trusted-certificate-passwords/{{ $index }}
      readOnly: true
    {{- end }}
    {{- end }}
    {{- /* The files of the sources are mounted by the user, e.g. from extraVolumes */}}
    {{- if and (include "xwiki.trustedCertificates.usesFiles" .) .Values.extraVolumeMounts }}
    {{- toYaml .Values.extraVolumeMounts | nindent 4 }}
    {{- end }}
{{- end }}
{{- end -}}

{{/*
Volume mount of the truststore in the XWiki container
*/}}
{{- define "xwiki.trustedCertificates.volumeMounts" -}}
{{- if include "xwiki.trustedCertificates.enabled" . }}
- name: trusted-certificates
  mountPath: /trusted-certificates
  readOnly: true
{{- end }}
{{- end -}}

{{/*
Volumes of the truststore and of its sources. The sources are optional, so that the init container
xwiki-trusted-certificates names the one that is missing in its log.
*/}}
{{- define "xwiki.trustedCertificates.volumes" -}}
{{- if include "xwiki.trustedCertificates.enabled" . }}
- name: trusted-certificates
  emptyDir: {}
{{- range $index, $source := .Values.trustedCertificates.sources }}
{{- $paths := include "xwiki.trustedCertificates.source" (dict "index" $index "source" $source) | fromJson }}
{{- /* A source that is not a map is refused by xwiki.validate, which runs after this template */}}
{{- $source = ternary $source dict (kindIs "map" $source) }}
{{- if $paths.sourceVolume }}
- name: trusted-certificates-{{ $index }}
  {{- if $source.secret }}
  secret:
    secretName: {{ $source.secret | quote }}
  {{- else }}
  configMap:
    name: {{ $source.configMap | quote }}
  {{- end }}
    optional: true
    items:
      - key: {{ $source.key | quote }}
        path: certificates
      {{- if and $source.passwordKey (not $source.passwordSecret) (not $source.passwordFile) }}
      - key: {{ $source.passwordKey | quote }}
        path: password
      {{- end }}
{{- end }}
{{- if $paths.passwordVolume }}
- name: trusted-certificates-{{ $index }}-password
  secret:
    secretName: {{ $source.passwordSecret | quote }}
    optional: true
    items:
      - key: {{ $source.passwordKey | quote }}
        path: password
{{- end }}
{{- end }}
{{- end }}
{{- end -}}
