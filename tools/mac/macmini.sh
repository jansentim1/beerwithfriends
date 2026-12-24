#!/bin/bash
# A rented Scaleway Mac mini for one working day: build, simulator, screen recordings, from tim-server.
#
#   tools/mac/macmini.sh up [type]    create (default M4-S, fr-par-1, 24 h commitment), wait, print the ssh line
#   tools/mac/macmini.sh status       what is running and since when
#   tools/mac/macmini.sh ssh [cmd]    ssh in as m1 (or run one command)
#   tools/mac/macmini.sh down         delete (Scaleway refuses before 24 h; the FAQ says auto-delete after 24 h
#                                     can be set in the console, and the server bills hourly until deleted)
#
# Needs once: `scw init` on this machine with an API key from the Scaleway console (IAM > API keys) and a
# project id; the SSH key is uploaded by `up` from ~/.ssh/scw_macmini.pub (made here if missing).
# Prices 2026-12-24 (ex VAT): M2-M 0.17, M4-S 0.22, M4-M 0.29 EUR/h; minimum 24 h = about EUR 5.30 for an M4-S.
# Tim, 2026-12-24: "huur maar een mac mini maar zet uit na sessies".
set -euo pipefail
ZONE=${SCW_ZONE:-fr-par-1}
NAME=${MACMINI_NAME:-pubdates-mac}
KEY=~/.ssh/scw_macmini
SCW=${SCW:-$HOME/bin/scw}
cmd=${1:-status}

server_json() { $SCW apple-silicon server list zone=$ZONE name=$NAME -o json; }
server_id() { server_json | python3 -c 'import sys,json;d=json.load(sys.stdin);print(d[0]["id"] if d else "")'; }
server_ip() { server_json | python3 -c 'import sys,json;d=json.load(sys.stdin);print(d[0]["ip"] if d else "")'; }

case "$cmd" in
  up)
    type=${2:-M4-S}
    if [ -n "$(server_id)" ]; then echo "already there:"; $SCW apple-silicon server list zone=$ZONE name=$NAME; exit 0; fi
    [ -f $KEY ] || ssh-keygen -t ed25519 -N "" -f $KEY -C "pubdates-macmini" >/dev/null
    pub=$(cat $KEY.pub)
    $SCW iam ssh-key list -o json | python3 -c 'import sys,json;ks=json.load(sys.stdin);sys.exit(0 if any(k["public_key"].split()[1]==sys.argv[1].split()[1] for k in ks) else 1)' "$pub" \
      || $SCW iam ssh-key create name=pubdates-macmini public-key="$pub" >/dev/null
    echo "creating $type in $ZONE (24 h minimum, hourly after; delete with 'down')"
    $SCW apple-silicon server create type=$type name=$NAME zone=$ZONE commitment-type=duration_24h -o json > /tmp/macmini-create.json
    id=$(python3 -c 'import json;print(json.load(open("/tmp/macmini-create.json"))["id"])')
    echo "server $id, waiting (a fresh Mac takes a few minutes; a non-default macOS up to an hour)"
    $SCW apple-silicon server wait $id zone=$ZONE >/dev/null
    ip=$(server_ip)
    echo "ready: ssh -i $KEY m1@$ip"
    for i in $(seq 1 30); do ssh -i $KEY -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 -o BatchMode=yes m1@$ip 'sw_vers -productVersion; xcodebuild -version | head -1' && break || sleep 20; done
    ;;
  status)
    $SCW apple-silicon server list zone=$ZONE
    ;;
  ssh)
    shift; ip=$(server_ip); [ -n "$ip" ] || { echo "no server"; exit 1; }
    ssh -i $KEY -o StrictHostKeyChecking=accept-new m1@$ip "$@"
    ;;
  down)
    id=$(server_id); [ -n "$id" ] || { echo "no server"; exit 0; }
    $SCW apple-silicon server delete $id zone=$ZONE && echo "deleting $id (takes ~30 min; billing stops when gone)"
    ;;
  *) echo "usage: $0 up [type] | status | ssh [cmd] | down"; exit 2;;
esac
