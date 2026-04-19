// ============================================================
// Module: Azure OpenAI Service
// ============================================================

@description('Resource name prefix')
param prefix string

@description('Deploy region')
param location string

@description('Resource tags')
param tags object

// --- Azure OpenAI Account ---
resource openaiAccount 'Microsoft.CognitiveServices/accounts@2024-04-01-preview' = {
  name: 'oai-${prefix}'
  location: location
  tags: tags
  kind: 'OpenAI'
  sku: {
    name: 'S0'
  }
  properties: {
    customSubDomainName: 'oai-${prefix}'
    publicNetworkAccess: 'Disabled'
    disableLocalAuth: true
    networkAcls: {
      defaultAction: 'Deny'
    }
  }
}

// --- GPT-4o Deployment ---
resource gpt4oDeployment 'Microsoft.CognitiveServices/accounts/deployments@2024-04-01-preview' = {
  parent: openaiAccount
  name: 'gpt-4o'
  sku: {
    name: 'Standard'
    capacity: 30
  }
  properties: {
    model: {
      format: 'OpenAI'
      name: 'gpt-4o'
      version: '2024-11-20'
    }
  }
}

// --- Outputs ---
output accountId string = openaiAccount.id
output accountName string = openaiAccount.name
output endpoint string = openaiAccount.properties.endpoint
