// ============================================================
// SPReAD 研究基盤 — ZnO Thin Film Discovery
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
param researchTopic string = 'AI-driven ZnO thin film discovery'

@description('Budget limit in JPY')
param budgetLimitJpy int = 5000000

@description('GPU cluster max nodes')
param gpuMaxNodes int = 2

@description('CPU cluster max nodes')
param cpuMaxNodes int = 4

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

module monitoring 'modules/monitoring.bicep' = {
  name: 'deploy-monitoring'
  params: {
    prefix: prefix
    location: location
    tags: tags
  }
}

module storage 'modules/storage.bicep' = {
  name: 'deploy-storage'
  params: {
    prefix: prefix
    location: location
    tags: tags
  }
}

module keyVault 'modules/keyvault.bicep' = {
  name: 'deploy-keyvault'
  params: {
    prefix: prefix
    location: location
    tags: tags
  }
}

module openai 'modules/openai.bicep' = {
  name: 'deploy-openai'
  params: {
    prefix: prefix
    location: location
    tags: tags
  }
}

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
    cpuMaxNodes: cpuMaxNodes
  }
}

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
