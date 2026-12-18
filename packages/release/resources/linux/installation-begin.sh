# The package manager owns this directory; it is not per-user service state.
install -d -m 755 /var/lib/edge-local
touch /var/lib/edge-local/installation.lock
chmod 444 /var/lib/edge-local/installation.lock
exec 9</var/lib/edge-local/installation.lock
flock -x -n 9 || {
  if systemctl is-active --quiet magnitude.service 2>/dev/null; then
    echo 'The Edge server is running. Stop it with `sudo systemctl stop magnitude` before changing its installation, then start it again.' >&2
  else
    echo 'Quit Edge for all users before changing its installation.' >&2
  fi
  exit 1
}
touch /var/lib/edge-local/installing
