#!/bin/bash

set -e

SRC="$HOME/jenkins_home"
DEST="$HOME/jenkins-backups"
KEEP=7

if [ ! -d "$SRC" ]; then
	echo "Error: $SRC does not exist"
	exit 1
fi

mkdir -p "$DEST"

STAMP=$(date '+%Y-%m-%d_%H-%M')
ARCHIVE="$DEST/jenkins-$STAMP.tar.gz"

tar czf "$ARCHIVE" -C "$SRC" \
	--exclude='workspace' \
	--exclude='caches' \
	--exclude='war' \
	--exclude='logs' \
	.

ls -1t "$DEST"/jenkins-*.tar.gz | tail -n +$((KEEP + 1)) | xargs -r rm -f

echo "Backup created: $ARCHIVE"
echo "Size: $(du -h "$ARCHIVE" | cut -f1)"
echo "Backups kept: $(ls -1 "$DEST"/jenkins-*.tar.gz | wc -l)"
