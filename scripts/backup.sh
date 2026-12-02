#!/bin/bash
cd /opt/helpdesk
set -euo pipefail
SITE=helpdesk.localhost
DEST=$(date +%Y%m%d)

rm -rf ./backups
docker compose cp frappe:/home/frappe/frappe-bench/sites/$SITE/private/backups ./backups
az copy "./backups/*" "https://$ST.blob.core.windows.net/backups/$DEST/?$SAS"

: "${ST:?Ustaw zmienna ST}"
: "${SAS:?Ustaw zmienna SAS}"