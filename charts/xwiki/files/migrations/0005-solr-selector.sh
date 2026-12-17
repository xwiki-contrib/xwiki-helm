#!/bin/sh
# Up to version 2.0.0-Beta.1 the pods of Solr were selected with the label "run: solr" only, shared by all the releases
# of the namespace. Since then the labels contain the name of the release. The selector of a StatefulSet is immutable:
# the StatefulSet is deleted with its pods, and "helm upgrade" creates it again. The volume claims are kept (Kubernetes
# only deletes them with their StatefulSet when its persistentVolumeClaimRetentionPolicy says so, which the chart never
# sets) and used again, since they are named after the StatefulSet.

migration_description() {
  echo "Replacing the StatefulSet of Solr by one selecting only the pods of the release, keeping its data"
}

migration_needed() {
  [ -n "$SOLR_FULLNAME" ] || return 1
  selector=$(statefulset_selector "$SOLR_FULLNAME")
  [ -n "$selector" ] && [ "$selector" != "$SOLR_SELECTOR" ]
}

migration_apply() {
  log "Deleting the StatefulSet $SOLR_FULLNAME and its pods (its volume claims are kept)"
  # Not delete_statefulset: the previous selector also matches the pods of the other releases of the namespace
  k delete statefulset "$SOLR_FULLNAME" --cascade=foreground --ignore-not-found --wait --timeout="${STEP_TIMEOUT}s"
}
