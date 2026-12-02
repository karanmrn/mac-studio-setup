#!/usr/bin/env bash
set +x
set -euo pipefail
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"

image=pubmax-actions-runner:ubuntu24-x64
name=pubmax-linux-mac-1

docker_ci() { docker --host "unix://$HOME/.colima/pubmax-ci/docker.sock" "$@"; }

while :; do
  if docker_ci container inspect "$name" >/dev/null 2>&1; then
    docker_ci wait "$name" >/dev/null 2>&1 || true
  else
    # df reports 1024-byte blocks. Fail closed if the reading is unavailable.
    available=$(df -Pk /System/Volumes/Data | awk 'NR == 2 {print $4}')
    if ! [[ "$available" =~ ^[0-9]+$ ]] || (( available < 39062500 )); then
      printf 'Runner start refused: less than 40 GB free or disk check failed\n' >&2
    else
      token=$(gh-axi api POST /repos/Singularityszn/pubmax/actions/runners/registration-token --jq .token)
      if [[ "$token" =~ ^[A-Za-z0-9_-]+$ ]]; then
        printf '%s\n' "$token" | docker_ci run --rm --interactive --init \
          --platform linux/amd64 --pull never --name "$name" --user 1001:1001 \
          --cap-drop ALL --security-opt no-new-privileges --pids-limit 1024 \
          --cpus 2 --memory 6g --shm-size 512m --log-driver local \
          "$image" "$name" || printf 'Runner container exited with an error\n' >&2
      else
        printf 'Runner registration token was invalid\n' >&2
      fi
      unset token
    fi
  fi
  sleep 15
done
