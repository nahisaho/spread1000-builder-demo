// ============================================================
// SPReAD 研究基盤 — Infectious Disease Modeling
// Main Bicep Template
// ============================================================

targetScope = 'resourceGroup'

// ============================================================
// Parameters
// ============================================================

@description('Deploy region')
param location string = resourceGroup().location

@description('Project name (resource name prefix)')
@minLength(3)
@maxLength(15)
param projectName string

@description('Environment name')
@allowed(['dev', 'prod'])
param environment string = 'dev'

@description('Tag: project owner')
param ownerName string

@description('Tag: research topic')
param researchTopic string = 'AI-integrated infectious disease modeling'

@description('Budget limit in JPY')
param budgetLimitJpy int = 5000000

@description('GPU cluster max nodes')
param gpuMaxNodes int = 2

// ============================================================
// Variables
// ============================================================

var prefix = '${projectName}-${environment}'
var tags = {
  Project: projectName
  Environment: environment
  Owner: ownerName
  ResearchTopic: researchTopic
  ManagedBy: 'Bicep'
  Program: 'SPReAD1000'
}

// ============================================================
// Modules
// ============================================================

// --- Monitoring (deployed first — no dependencies) ---
module monitoring 'modules/monitoring.bicep' = {
  name: 'deploy-monitoring'
  params: {
    prefix: prefix
    location: location
    tags: tags
  }
}

// --- Storage ---
module storage 'modules/storage.bicep' = {
  name: 'deploy-storage'
  params: {
    prefix: prefix
    location: location
    tags: tags
  }
}

// --- Key Vault ---
module keyVault 'modules/keyvault.bicep' = {
  name: 'deploy-keyvault'
  params: {
    prefix: prefix
    location: location
    tags: tags
  }
}

// --- Azure OpenAI Service ---
module openai 'modules/openai.bicep' = {
  name: 'deploy-openai'
  params: {
    prefix: prefix
    location: location
    tags: tags
  }
}

// --- Azure Machine Learning (depends on storage, KV, monitoring) ---
module machineLearning 'modules/machinelearning.bicep' = {
  name: 'deploy-machinelearning'
  params: {
    prefix: prefix
    location: location
    tags: tags
    storageAccountId: storage.outputs.storageAccountId
    keyVaultId: keyVault.outputs.keyVaultId
    appInsightsId: monitoring.outputs.appInsightsId
    gpuMaxNodes: gpuMaxNodes
  }
}

// --- Budget Alert ---
module budget 'modules/budget.bicep' = {
  name: 'deploy-budget'
  params: {
    prefix: prefix
    budgetLimitJpy: budgetLimitJpy
    ownerEmail: ownerName
  }
}

// ============================================================
// Outputs
// ============================================================

output resourceGroupName string = resourceGroup().name
output mlWorkspaceName string = machineLearning.outputs.workspaceName
output storageAccountName string = storage.outputs.storageAccountName
output keyVaultName string = keyVault.outputs.keyVaultName
output openaiAccountName string = openai.outputs.accountName
output logAnalyticsWorkspaceId string = monitoring.outputs.logAnalyticsWorkspaceId
