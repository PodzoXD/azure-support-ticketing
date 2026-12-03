# Azure Support Ticketing

Ticketing system for a 6-person IT support company, deployed on Microsoft Azure
as Infrastructure as Code (Bicep). Proof of concept for replacing osTicket
with Frappe Helpdesk.

## Architecture

![Frappe Helpdesk running on Azure](docs/helpdesk.png)

- Virtual network `10.0.0.0/16` with two subnets: `snet-app` (`10.0.1.0/24`)
  and `snet-db` (`10.0.2.0/24`)
- Network Security Group on `snet-app`: inbound SSH (22) and Frappe (8000, 9000)
  allowed only from one admin IP, everything else blocked by the default rules
- Ubuntu 24.04 LTS VM (`Standard_D2s_v5`), SSH key authentication only,
  password login disabled
- Static public IP and network interface
- Resource group budget with an e-mail alert at 80% of the limit
- Frappe Helpdesk installed automatically by cloud-init (Docker Compose), reachable on port 8000 only from the admin IP
- Tags (`projekt`, `srodowisko`, `wlasciciel`) on all resources for cost tracking
- Azure Monitor metric alert: average CPU above 80% over 5 minutes, e-mail through an action group
  
> Note: Frappe runs from the upstream development Docker setup (default admin
> credentials, HTTP only). Proof of concept, not a production deployment.

## Deploy

```bash
az group create --name rg-ticketing-dev --location germanywestcentral

az deployment group create \
  --resource-group rg-ticketing-dev \
  --template-file infra/main.bicep \
  --parameters myIp=$(curl -4 -s ifconfig.me) \
               adminPublicKey="$(cat ~/.ssh/id_ed25519.pub)" \
               budgetEmail=you@example.com
```

Backup storage lives in its own resource group, so it survives deleting the app environment:

```bash
az group create --name rg-ticketing-backup --location germanywestcentral

az deployment group create \
  --resource-group rg-ticketing-backup \
  --template-file infra/storage.bicep
```

Preview changes first with `az deployment group what-if` (same parameters).
Clean up: `az group delete --name rg-ticketing-dev --yes`. The backup resource group is kept on purpose


## Backup and restore

Backups of the Frappe site (database, public and private files, site config)
are stored in Azure Blob Storage, outside the VM and outside its resource group.

**Storage (`infra/storage.bicep`)**
- StorageV2 account (LRS) in a separate resource group `rg-ticketing-backup`,
  container `backups` with public access disabled
- Soft delete for blobs and containers (7 days) and blob versioning, so a deleted
  or overwritten backup can be recovered
- Lifecycle management rule: backups move to the Cool tier after 30 days and are
  deleted after 90 days; previous versions are deleted after 30 days

**Backup**
1. `bench --site helpdesk.localhost backup --with-files` inside the Frappe container
2. Upload with AzCopy using a SAS token bound to a stored access policy with
   write-only permissions (`acw`): the VM can add backups but cannot read, list
   or delete them. Access can be revoked by changing or deleting the policy,
   without rotating the account keys.

The steps above are automated in `scripts/backup.sh`. Run it on the VM from the
repository directory. It needs two environment variables: `ST` (storage account
name) and `SAS` (a token from the `backup-write` stored access policy). Secrets
are never stored in the repository.

```bash
export ST=<storage-account-name>
export SAS='<sas-token>'
sudo -E ./scripts/backup.sh
```

`sudo` is needed because the Docker Compose files live in a root-owned directory;
`-E` passes `ST` and `SAS` through to the script. Each run uploads to a dated
folder, for example `backups/20261203/`.

**Restore**
1. Separate stored access policy with read and list permissions (`rl`) and a short
   expiry, deleted after the restore
2. Download with AzCopy, copy into the container, then
   `bench --site helpdesk.localhost restore <db.sql.gz> --with-public-files <files.tar> --with-private-files <private-files.tar>`

**Known issue:** the dump contains a `NOTE_VERBOSITY` statement that MariaDB 10.8
does not recognise (`ERROR 1193`). It only controls warning verbosity, so the line
is removed before restoring:

```bash
gunzip -c <db>.sql.gz | sed '/NOTE_VERBOSITY/d' | gzip > fixed-database.sql.gz
```

**Tested on 30 Nov 2026:** created a test ticket, took a backup, deleted the whole
`rg-ticketing-dev` resource group, redeployed from scratch and restored from Blob
Storage. The test ticket was back.


## Roadmap

- [x] Network, NSG, VM and budget as code
- [x] Frappe Helpdesk in Docker on the VM (cloud-init)
- [x] Backups with a tested restore
- [x] Azure Monitor alerts
