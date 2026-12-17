#!/bin/sh
# Fills the volume of a XWiki node (mounted on /volume) with the permanent directory that the nodes of the cluster
# shared (mounted on /shared, read only). Executed by 0004-xwiki-node-volumes.sh while XWiki is stopped. It is only
# called for a volume that no node has used yet: the content left by an interrupted copy is deleted first.
#
# Not copied:
# - the attachments ("store/file"), which stay shared
# - the identifier of the node ("observation"): XWiki generates it, and it must be different on each node
# - what XWiki creates again ("tmp", "cache" and "jgroups")
set -eu

SHARED=/shared
VOLUME=/volume

# Calls a command for each entry of a directory, except the entries with the names given
# Usage: for_each_entry <command> <directory> [name]...
for_each_entry() {
  command=$1
  directory=$2
  shift 2
  for entry in "$directory"/* "$directory"/.[!.]* "$directory"/..?*; do
    # The patterns without match are left as is
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    for name in "$@"; do
      [ "${entry##*/}" != "$name" ] || continue 2
    done
    "$command" "$entry"
  done
}

delete_entry() {
  rm -rf "$1"
}

copy_entry() {
  echo "Copying ${1#"$SHARED"/}"
  # The cp of busybox fails without any message when it cannot read a directory
  if ! cp -a "$1" "$VOLUME/${1#"$SHARED"/}"; then
    echo "ERROR: Cannot copy ${1#"$SHARED"/} from the shared volume: the user $(id -u) of this pod must be able" \
      "to read all of it. On NFS with root_squash, the server gives the user 0 the rights of its anonymous user:" \
      "make these files readable by this user, or allow the user 0 (no_root_squash) during the upgrade. Then" \
      "upgrade again." >&2
    exit 1
  fi
}

for_each_entry delete_entry "$VOLUME" lost+found
for_each_entry copy_entry "$SHARED" lost+found store observation tmp cache jgroups
if [ -d "$SHARED/store" ]; then
  mkdir "$VOLUME/store"
  for_each_entry copy_entry "$SHARED/store" file
  # Only root can give a directory to another user
  if [ "$(id -u)" = 0 ]; then
    chown "$(stat -c %u:%g "$SHARED/store")" "$VOLUME/store"
  fi
  chmod "$(stat -c %a "$SHARED/store")" "$VOLUME/store"
fi
sync
echo "Done: $(du -sh "$VOLUME" | cut -f 1) in the volume of the node"
