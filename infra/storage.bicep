param location string = resourceGroup().location
param tags object = {
  projekt: 'ticketing'
  srodowisko: 'dev'
  wlasciciel: 'mateusz'
}

resource storage 'Microsoft.Storage/storageAccounts@2026-09-01' = {
  name: 'st${uniqueString(resourceGroup().id)}'
  location: location
  tags: tags
  sku: { name: 'Standard_LRS' }
  kind: 'StorageV2'
  properties: {
    accessTier: 'Hot'
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    allowBlobPublicAccess: false
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2026-09-01' = {
  parent: storage
  name: 'default'
  properties: {
    isVersioningEnabled: true
    deleteRetentionPolicy: {
      enabled: true
      days: 7
    }
    containerDeleteRetentionPolicy: {
      enabled: true
      days: 7
    }
  }
}

resource backupsContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2026-09-01' = {
  parent: blobService
  name: 'backups'
  properties: {
    publicAccess: 'None'
  }
}

resource policies 'Microsoft.Storage/storageAccounts/managementPolicies@2026-09-01'={
  parent: storage
  name: 'default'
  properties:{
    policy:{
      rules:[
        { enabled: true
          name: 'backups-cool-then-delete'
          type:'Lifecycle'
          definition:{
            filters:{
              blobTypes:['blockBlob']
              prefixMatch:['backups/']
            }
            actions:{
              baseBlob:{
                tierToCool:{daysAfterModificationGreaterThan: 30}
                delete:{daysAfterModificationGreaterThan:90}
                
              }
              version:{
                delete:{
                  daysAfterCreationGreaterThan:30
                }
              }
            }
          }

        }
      ]
    }
  }
}

output storageAccountName string = storage.name
