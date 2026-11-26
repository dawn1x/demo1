#!/bin/bash
while true; do
  ssh -N -L 6199:127.0.0.1:6199 -p <SSH_PORT> \
      -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 \
      root@<SERVER_IP>
  sleep 5
done
