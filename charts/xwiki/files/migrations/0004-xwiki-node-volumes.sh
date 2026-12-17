#!/bin/sh
# Up to version 2.0.0-Beta.1 the nodes of a XWiki cluster shared the whole permanent directory, by default in a volume
# claim named "xwiki". Since then they only share the attachments ("store/file") and each node has its own volume,
# created from the volumeClaimTemplates of the StatefulSet. They are immutable: the StatefulSet (or the Deployment) is
# deleted and "helm upgrade" creates it again.
# The shared volume is kept for the attachments, as persistence.shared.existingClaim (or customVolume). The volume of
# each node is created first and filled with the rest of the shared one, by a pod running xwiki-node-volume.sh while
# XWiki is stopped. The identifier of the node and the temporary files are not copied, XWiki creates them again.
# The old workload is scaled down to 0 and only deleted at the end, so an interrupted migration is completed by the next
# run, and the previous release can still be restored. A claim is annotated until the end of the migration: without
# this annotation its volume belongs to a node already in use, and the migration never writes in it.
# The claim "xwiki" was also the one of a Deployment without cluster. The chart now names it after the release: the
# check of this migration makes sure that the administrator keeps the previous one, nothing else has to be changed.

NODE_ANNOTATION="xwiki.org/migration-xwiki-node-volume"

# The kind of a workload, then a line per volume of its pods: "<name>:<claim, if any>:<all its keys>"
VOLUMES_TEMPLATE='{{ .kind }}{{ range .spec.template.spec.volumes }}{{ "\n" }}{{ .name }}:'
VOLUMES_TEMPLATE="$VOLUMES_TEMPLATE"'{{ with .persistentVolumeClaim }}{{ .claimName }}{{ end }}:'
VOLUMES_TEMPLATE="$VOLUMES_TEMPLATE"'{{ range $key, $_ := . }}{{ $key }},{{ end }}{{ end }}'

# A line per claim: "<name> <value of the annotation of the migration>"
CLAIMS_TEMPLATE='{{ range .items }}{{ .metadata.name }} {{ with .metadata.annotations }}'
CLAIMS_TEMPLATE="$CLAIMS_TEMPLATE{{ index . \"$NODE_ANNOTATION\" }}"'{{ end }}{{ "\n" }}{{ end }}'

migration_description() {
  echo "Giving each XWiki node its own volume, and keeping the shared one for the attachments"
}

# Finds the current workload of XWiki:
#   KIND          statefulset or deployment, empty when there is none
#   DATA          how its pods share the permanent directory: "claim", "custom" (any other volume), or empty when they
#                 don't share it
#   DATA_CLAIM    claim of the permanent directory when DATA is "claim"
#   ATTACHMENTS   claim of the volume holding only the attachments, if any
read_workload() {
  KIND=""
  for kind in statefulset deployment; do
    volumes=$(k get "$kind" "$FULLNAME" --ignore-not-found -o go-template="$VOLUMES_TEMPLATE") \
      || fail "Cannot read the $kind $FULLNAME"
    if [ -n "$volumes" ]; then
      KIND=$kind
      break
    fi
  done
  DATA=""
  DATA_CLAIM=$(echo "$volumes" | sed -n 's/^xwiki-data:\(.*\):.*$/\1/p')
  ATTACHMENTS=$(echo "$volumes" | sed -n 's/^xwiki-shared:\(.*\):.*$/\1/p')
  if [ -n "$DATA_CLAIM" ]; then
    DATA=claim
  elif echo "$volumes" | grep "^xwiki-data:" | grep -qv emptyDir; then
    DATA=custom
  fi
}

# Claims of the nodes annotated by the migration, a line per claim: "<name> <pending or copied>"
annotated_claims() {
  claims=$(k get pvc -o go-template="$CLAIMS_TEMPLATE") || fail "Cannot read the volume claims"
  echo "$claims" | grep -E "^xwiki-data-$FULLNAME-[0-9]+ (pending|copied)$" || true
}

# Claims that the StatefulSet expects
node_claims() {
  ordinal=0
  while [ "$ordinal" -lt "$XWIKI_REPLICAS" ]; do
    echo "xwiki-data-$FULLNAME-$ordinal"
    ordinal=$((ordinal + 1))
  done
}

# Whether the volumes of the nodes can be filled from the shared volume of the new release
has_source() {
  [ "$XWIKI_SHARED" = existingClaim ] || [ "$XWIKI_SHARED" = customVolume ]
}

# Checks that XWiki keeps its volume when it's not a cluster
check_single_claim() {
  [ "$DATA" = claim ] || return 0
  if [ "$DATA_CLAIM" = xwiki ] && [ "$XWIKI_CLAIM" != xwiki ]; then
    fail "XWiki uses the volume claim xwiki, which contains its data. Keep it by setting" \
      "persistence.existingClaim: xwiki. To use another volume on purpose, add 0004-xwiki-node-volumes to" \
      "migrations.skip"
  fi
  if [ "$DATA_CLAIM" = "$XWIKI_CLAIM" ] && [ -n "$XWIKI_CLAIM_STORAGE_CLASS" ]; then
    storage_class=$(k get pvc "$DATA_CLAIM" --ignore-not-found -o jsonpath='{.spec.storageClassName}')
    if [ "$storage_class" != "$XWIKI_CLAIM_STORAGE_CLASS" ]; then
      fail "The storage class of the volume claim $DATA_CLAIM cannot be changed from $storage_class to" \
        "$XWIKI_CLAIM_STORAGE_CLASS. Keep the claim as it is by setting persistence.existingClaim: $DATA_CLAIM"
    fi
  fi
}

migration_check() {
  read_workload
  if [ "$XWIKI_CLUSTER" != true ]; then
    check_single_claim
    return 0
  fi
  if [ "$DATA" = claim ]; then
    if [ "$XWIKI_SHARED" != existingClaim ] || [ "$XWIKI_SHARED_CLAIM" != "$DATA_CLAIM" ]; then
      fail "The XWiki nodes share the volume claim $DATA_CLAIM, which contains the attachments. Keep it by setting" \
        "persistence.shared.existingClaim: $DATA_CLAIM"
    fi
  elif [ "$DATA" = custom ]; then
    if [ "$XWIKI_SHARED" != customVolume ]; then
      fail "The XWiki nodes share a custom volume, which contains the attachments. Keep it by moving the value of" \
        "persistence.customVolume to persistence.shared.customVolume"
    fi
  elif [ -n "$KIND" ] && [ "$XWIKI_SHARED" = claim ] && [ "$ATTACHMENTS" != "$XWIKI_SHARED_CLAIM" ]; then
    fail "The current attachments of XWiki are not in the new volume claim $XWIKI_SHARED_CLAIM: they would not be" \
      "found anymore. Copy them to the directory store/file of an existing claim, and set" \
      "persistence.shared.existingClaim to its name. Without persistence.shared, they are in the directory store/file" \
      "of the claims xwiki-data-$FULLNAME-*. Without any attachment to keep, add 0004-xwiki-node-volumes to" \
      "migrations.skip"
  elif [ -z "$XWIKI_SHARED" ] && echo "$volumes" | grep -q "^xwiki-shared:"; then
    if [ -n "$ATTACHMENTS" ]; then
      keep="persistence.shared.existingClaim: $ATTACHMENTS"
    else
      keep="persistence.shared.customVolume to its current value"
    fi
    fail "The attachments of XWiki may still be in the volume shared by the nodes, which is not used anymore with the" \
      "new values: they would not be found. Keep this volume by setting $keep. With store.blobStoreType=s3, XWiki" \
      "then moves the attachments to S3 when it starts, if the bucket is still empty. Once they are no longer needed" \
      "in this volume, remove it by adding 0004-xwiki-node-volumes to migrations.skip for one upgrade"
  fi
  if [ -n "$DATA" ]; then
    annotated=$(annotated_claims)
    for claim in $(node_claims); do
      found=$(k get pvc "$claim" --ignore-not-found -o name) || fail "Cannot read the volume claim $claim"
      if [ -n "$found" ] && ! echo "$annotated" | grep -q "^$claim "; then
        fail "The volume claim $claim already exists but the cluster does not use it. The migration doesn't overwrite" \
          "it: check whether its data is still useful, then delete the claim"
      fi
    done
  else
    annotated=$(annotated_claims)
    if echo "$annotated" | grep -q " pending$" && ! has_source; then
      fail "The volumes of the XWiki nodes are not completely filled. Set persistence.shared to the volume that the" \
        "nodes shared before the migration was interrupted"
    fi
  fi
}

migration_needed() {
  [ "$XWIKI_CLUSTER" = true ] && has_source || return 1
  read_workload
  annotated=$(annotated_claims) || exit 1
  [ -n "$DATA" ] || [ -n "$annotated" ]
}

# Scales the workload down to 0 and waits for the end of its pods
# Usage: stop_xwiki <label selector of its pods>
stop_xwiki() {
  log "Stopping XWiki ($KIND $FULLNAME)"
  k scale "$KIND" "$FULLNAME" --replicas=0
  deadline=$(($(date +%s) + STEP_TIMEOUT))
  while :; do
    pods=$(k get pods --selector "$1" --field-selector status.phase!=Succeeded,status.phase!=Failed -o name)
    [ -n "$pods" ] || break
    if [ "$(date +%s)" -ge "$deadline" ]; then
      fail "XWiki is still running after ${STEP_TIMEOUT}s: $pods"
    fi
    sleep 5
  done
}

migration_apply() {
  read_workload
  if [ -n "$DATA" ]; then
    # The claim created by the chart is not a resource of the new release: Helm deletes it without this annotation
    if [ "$DATA" = claim ] && [ "$(annotation pvc "$DATA_CLAIM" helm.sh/resource-policy)" != keep ]; then
      annotate pvc "$DATA_CLAIM" helm.sh/resource-policy keep
    fi
    selector=$(k get "$KIND" "$FULLNAME" \
      -o go-template='{{ range $k, $v := .spec.selector.matchLabels }}{{ $k }}={{ $v }},{{ end }}')
    # Pods left by the migrations of older versions of the chart can have the labels of XWiki too
    selector="${selector}app.kubernetes.io/component!=migrations"
    # XWiki may have run since an interrupted migration, if the previous release was restored
    annotated=$(annotated_claims)
    for claim in $(echo "$annotated" | sed -n 's/ copied$//p'); do
      annotate pvc "$claim" "$NODE_ANNOTATION" pending
    done
    stop_xwiki "$selector"
    for claim in $(node_claims); do
      found=$(k get pvc "$claim" --ignore-not-found -o name)
      if [ -z "$found" ]; then
        sed "s|__CLAIM__|$claim|g" "$MIGRATIONS_DIR/xwiki-node-claim.yaml" | k create -f -
      fi
    done
  fi
  annotated=$(annotated_claims)
  for claim in $(echo "$annotated" | sed -n 's/ pending$//p'); do
    run_pod xwiki-pod.yaml "$FULLNAME-migration" "$claim" xwiki-node-volume.sh
    annotate pvc "$claim" "$NODE_ANNOTATION" copied
  done
  annotated=$(annotated_claims)
  if [ -n "$DATA" ]; then
    for claim in $(node_claims); do
      echo "$annotated" | grep -qx "$claim copied" || fail "The volume claim $claim was not filled"
    done
    if [ "$KIND" = statefulset ]; then
      delete_statefulset "$FULLNAME" "$selector"
    else
      log "Deleting the Deployment $FULLNAME"
      k delete deployment "$FULLNAME" --ignore-not-found --wait --timeout="${STEP_TIMEOUT}s"
    fi
  fi
  for claim in $(echo "$annotated" | sed 's/ .*$//'); do
    annotate pvc "$claim" "$NODE_ANNOTATION"
  done
  log "XWiki now only uses the directory store/file of the shared volume. The content that each node needs from the" \
    "other ones was copied to its own volume: they can be deleted from the shared volume once the upgrade is validated."
}
