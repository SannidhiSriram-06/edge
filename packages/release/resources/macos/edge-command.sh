#!/bin/sh
# `edge` is usually reached through a symlink on PATH, so follow it to the app that holds the service.
self=$(/usr/bin/readlink -f "$0") || exit 1
exec "$(dirname "$self")/edge-service" __cli "$@"
