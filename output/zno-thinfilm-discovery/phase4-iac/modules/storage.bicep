// ============================================================
// Module: Storage Account (Blob + ADLS Gen2)
// ============================================================

@description('Resource name prefix')
param prefix string

@description('Deploy region')
param location string

@description('Resource tags')
param tags object

var storageNameClean = replace(replace('st${prefix}', '-', ''), '_', '')
var storageName = length(storageNameClean) > 24 ? substring(storageNameClean, 0, 24) : storageNameClean

// --- Storage Account ---
resource storageAccount 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: storageName
  location: location
  tags: tags
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    accessTier: 'Hot'
    supportsHttpsTrafficOnly: true
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
    allowSharedKeyAccess: false
    isHnsEnabled: true
    networkAcls: {
      defaultAction: 'Deny'
      bypass: 'AzureServices'
    }
    deleteRetentionPolicy: {
      enabled: true
      days: 7
    }
  }
}

// --- Blob Services ---
resource blobServices 'Microsoft.Storage/storageAccounts/blobServices@2023-05-01' = {
  parent: storageAccount
  name: 'default'
  properties: {
    deleteRetentionPolicy: {
      enabled: true
      days: 7
    }
    isVersioningEnabled: true
  }
}

// --- Research Data Container ---
resource containerResearch 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  parent: blobServices
  name: 'research-data'
  properties: {
    publicAccess: 'None'
  }
}

// --- Archive Container ---
resource containerArchive 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  parent: blobServices
  name: 'archive'
  properties: {
    publicAccess: 'None'
  }
}

// --- Lifecycle Management (Hot → Cool after 30 days) ---
resource lifecyclePolicy 'Microsoft.Storage/storageAccounts/managementPolicies@2023-05-01' = {
  parent: storageAccount
  name: 'default'
  properties: {
    policy: {
      rules: [
        {
          name: 'hot-to-cool-30d'
          enabled: true
          type: 'Lifecycle'
          definition: {
            filters: {
              blobTypes: ['blockBlob']
              prefixMatch: ['archive/']
            }
            actions: {
              baseBlob: {
                tierToCool: {
                  daysAfterModificationGreaterThan: 30
                }
              }
            }
          }
        }
      ]
    }
  }
}

// --- Outputs ---
output storageAccountId string = storageAccount.id
output storageAccountName string = storageAccount.name
