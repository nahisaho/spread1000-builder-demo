// ============================================================
// Module: Azure Machine Learning (Workspace + Compute)
// ============================================================

@description('Resource name prefix')
param prefix string

@description('Deploy region')
param location string

@description('Resource tags')
param tags object

@description('Storage Account resource ID')
param storageAccountId string

@description('Key Vault resource ID')
param keyVaultId string

@description('Application Insights resource ID')
param appInsightsId string

@description('GPU cluster max nodes')
param gpuMaxNodes int = 2

@description('CPU cluster max nodes')
param cpuMaxNodes int = 4

// --- AML Workspace (Managed VNet) ---
resource workspace 'Microsoft.MachineLearningServices/workspaces@2024-04-01' = {
  name: 'mlw-${prefix}'
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  sku: {
    name: 'Basic'
    tier: 'Basic'
  }
  properties: {
    friendlyName: 'ZnO Thin Film Discovery'
    storageAccount: storageAccountId
    keyVault: keyVaultId
    applicationInsights: appInsightsId
    managedNetwork: {
      isolationMode: 'AllowOnlyApprovedOutbound'
    }
  }
}

// --- GPU Compute Cluster (NC6s_v3 / V100 16GB) ---
resource gpuCluster 'Microsoft.MachineLearningServices/workspaces/computes@2024-04-01' = {
  parent: workspace
  name: 'cc-gpu-v100'
  location: location
  tags: tags
  properties: {
    computeType: 'AmlCompute'
    properties: {
      vmSize: 'Standard_NC6s_v3'
      scaleSettings: {
        minNodeCount: 0
        maxNodeCount: gpuMaxNodes
        nodeIdleTimeBeforeScaleDown: 'PT10M'
      }
      vmPriority: 'LowPriority'
      enableNodePublicIp: false
      remoteLoginPortPublicAccess: 'Disabled'
    }
  }
}

// --- CPU Compute Cluster (D16s_v5) ---
resource cpuCluster 'Microsoft.MachineLearningServices/workspaces/computes@2024-04-01' = {
  parent: workspace
  name: 'cc-cpu-d16'
  location: location
  tags: tags
  properties: {
    computeType: 'AmlCompute'
    properties: {
      vmSize: 'Standard_D16s_v5'
      scaleSettings: {
        minNodeCount: 0
        maxNodeCount: cpuMaxNodes
        nodeIdleTimeBeforeScaleDown: 'PT10M'
      }
      vmPriority: 'LowPriority'
      enableNodePublicIp: false
      remoteLoginPortPublicAccess: 'Disabled'
    }
  }
}

// --- Compute Instance (DS11_v2 / Dev) ---
resource computeInstance 'Microsoft.MachineLearningServices/workspaces/computes@2024-04-01' = {
  parent: workspace
  name: 'ci-dev'
  location: location
  tags: tags
  properties: {
    computeType: 'ComputeInstance'
    properties: {
      vmSize: 'Standard_DS11_v2'
      enableNodePublicIp: false
      idleTimeBeforeShutdown: 'PT30M'
    }
  }
}

// --- Outputs ---
output workspaceId string = workspace.id
output workspaceName string = workspace.name
output workspacePrincipalId string = workspace.identity.principalId
