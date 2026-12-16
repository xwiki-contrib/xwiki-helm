#!/bin/sh
# MySQL is deployed by default only when no other database is chosen: enabling another database, or setting the host of
# an external one, removes the MySQL of the release. Its data is not copied to the other database, so this check stops
# the upgrade when the release has a MySQL that the values don't ask to keep nor to remove. Setting mysql.enabled
# explicitly confirms the choice.

mysql_statefulset() {
  k get statefulset "$RELEASE_NAME-mysql" --ignore-not-found -o name
}

migration_description() {
  echo "Checking that the MySQL of the release is not removed by mistake"
}

migration_needed() {
  [ -n "${MYSQL_UNSET:-}" ] && [ "$DB_TYPE" != mysql ] || return 1
  # "set -e" does not apply here: without this, an error of kubectl would let the upgrade continue
  statefulset=$(mysql_statefulset) || fail "Cannot check whether the StatefulSet $RELEASE_NAME-mysql exists"
  [ -n "$statefulset" ]
}

migration_apply() {
  fail "The release has a MySQL database ($RELEASE_NAME-mysql) that this upgrade would remove, because" \
    "${DB_TYPE:-an external database} is now selected. The data of XWiki may be in this MySQL, and it is not copied" \
    "to the other database: XWiki could start empty. Find the database that XWiki uses now with:" \
    "kubectl -n $NAMESPACE get configmap $FULLNAME -o jsonpath='{.data.DB_HOST}'" \
    "- If it is $RELEASE_NAME-mysql, set mysql.enabled=true and disable the other databases to keep using it." \
    "- Otherwise, set mysql.enabled=false to confirm that MySQL is not used anymore."
}
