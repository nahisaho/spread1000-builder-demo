# Deployment Procedure Checklist

## Basic Information

- **Project Name**: infectious-disease-modeling
- **Environment**: dev / prod
- **Region**: East US
- **Subscription ID**: （デプロイ時に入力）
- **Execution Date/Time**: （デプロイ時に記録）

---

## 1. Prerequisites Check

| # | Item | Status | Notes |
|---|------|--------|-------|
| 1 | Azure CLI v2.60+ | ☐ | `az version` で確認。Version: |
| 2 | Bicep CLI | ☐ | `az bicep version` で確認。Version: |
| 3 | Azure Login | ☐ | `az account show` で確認。Account: |
| 4 | Subscription Selected | ☐ | `az account set --subscription <ID>` で設定。ID: |
| 5 | GPU VM Quota Verified | ☐ | `az vm list-usage --location eastus -o table \| grep NC` で確認。Required: 24 vCPU / Available: |
| 6 | Resource Providers Registered | ☐ | 下記コマンドで確認。Unregistered: |
| 7 | Bicep Lint Passed | ☐ | `az bicep build --file main.bicep` で確認。Error count: 0 |

### Resource Provider 登録確認コマンド

```bash
# 必要な Resource Provider の一括確認
for provider in Microsoft.MachineLearningServices Microsoft.CognitiveServices \
  Microsoft.Storage Microsoft.KeyVault Microsoft.Insights \
  Microsoft.OperationalInsights Microsoft.Consumption; do
  echo -n "${provider}: "
  az provider show -n ${provider} --query registrationState -o tsv
done
```

### 未登録プロバイダーの登録

```bash
az provider register --namespace Microsoft.MachineLearningServices
az provider register --namespace Microsoft.CognitiveServices
```

## 2. Resource Group

| Item | Value |
|------|-------|
| Resource Group Name | rg-idmodeling-dev / rg-idmodeling-prod |
| Region | eastus |
| Status | ☐ Create New / ☐ Use Existing |

### 作成コマンド

```bash
# Dev 環境
az group create \
  --name rg-idmodeling-dev \
  --location eastus \
  --tags Project=idmodeling Environment=dev Program=SPReAD1000

# Prod 環境
az group create \
  --name rg-idmodeling-prod \
  --location eastus \
  --tags Project=idmodeling Environment=prod Program=SPReAD1000
```

## 3. What-If Results

### 実行コマンド

```bash
az deployment group what-if \
  --resource-group rg-idmodeling-dev \
  --template-file output/infectious-disease-modeling/phase4-iac/main.bicep \
  --parameters output/infectious-disease-modeling/phase4-iac/parameters/dev.bicepparam
```

| Operation | Resource Count |
|-----------|---------------|
| Create | |
| Modify | |
| Delete | |
| NoChange | |

- ⚠️ Unexpected Deletions: ☐ None / ☐ Found (Details: )
- User Approval: ☐ Obtained (Approval Date/Time: )

## 4. Deployment Execution Results

### 実行コマンド

```bash
az deployment group create \
  --resource-group rg-idmodeling-dev \
  --template-file output/infectious-disease-modeling/phase4-iac/main.bicep \
  --parameters output/infectious-disease-modeling/phase4-iac/parameters/dev.bicepparam \
  --name deploy-idmodeling-$(date +%Y%m%d-%H%M%S) \
  --verbose
```

| Item | Value |
|------|-------|
| Deployment Name | deploy-idmodeling-YYYYMMDD-HHMMSS |
| Start Time | |
| End Time | |
| ProvisioningState | ☐ Succeeded / ☐ Failed |
| Error | |

### Deployed Resources

| # | Resource Name | Resource Type | Status |
|---|--------------|---------------|--------|
| 1 | log-idmodeling-dev | Log Analytics Workspace | ☐ Succeeded |
| 2 | appi-idmodeling-dev | Application Insights | ☐ Succeeded |
| 3 | st\*idmodelingdev | Storage Account | ☐ Succeeded |
| 4 | kv-idmodeling-dev | Key Vault | ☐ Succeeded |
| 5 | oai-idmodeling-dev | Azure OpenAI Service | ☐ Succeeded |
| 6 | mlw-idmodeling-dev | AML Workspace | ☐ Succeeded |
| 7 | cc-gpu-a100 | GPU Compute Cluster (A100) | ☐ Succeeded |
| 8 | ci-dev | Compute Instance (D4as_v5) | ☐ Succeeded |
| 9 | budget-idmodeling-dev | Budget Alert | ☐ Succeeded |

## 5. OIDC Federation Setup

### 手順

```bash
# 1. アプリ登録の作成
az ad app create --display-name "sp-idmodeling-deploy"
APP_ID=$(az ad app list --display-name "sp-idmodeling-deploy" --query "[0].appId" -o tsv)

# 2. サービスプリンシパルの作成
az ad sp create --id $APP_ID
SP_OBJECT_ID=$(az ad sp show --id $APP_ID --query "id" -o tsv)

# 3. フェデレーテッド資格情報の追加（main ブランチ用）
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "github-main",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:<OWNER>/<REPO>:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

# 4. RBAC ロール割り当て（リソースグループスコープ）
RG_ID=$(az group show -n rg-idmodeling-dev --query id -o tsv)
az role assignment create \
  --assignee $SP_OBJECT_ID \
  --role "Contributor" \
  --scope $RG_ID
```

| # | Item | Status |
|---|------|--------|
| 1 | Create Entra ID App Registration | ☐ |
| 2 | Add Federated Credential (main branch) | ☐ |
| 3 | RBAC Role Assignment (Contributor on RG) | ☐ |
| 4 | GitHub Secrets: AZURE_CLIENT_ID | ☐ |
| 5 | GitHub Secrets: AZURE_TENANT_ID | ☐ |
| 6 | GitHub Secrets: AZURE_SUBSCRIPTION_ID | ☐ |
| 7 | GitHub Variables: RESOURCE_GROUP | ☐ |

## 6. Post-Deployment Verification

### 検証コマンド

```bash
# 1. 全リソースの状態確認
az resource list -g rg-idmodeling-dev -o table

# 2. タグの確認
az resource list -g rg-idmodeling-dev \
  --query "[].{Name:name, Tags:tags}" -o table

# 3. Key Vault の確認
az keyvault show --name kv-idmodeling-dev -g rg-idmodeling-dev

# 4. ML Workspace の確認
az ml workspace show --name mlw-idmodeling-dev -g rg-idmodeling-dev

# 5. Compute Cluster のスケール設定確認
az ml compute show --name cc-gpu-a100 \
  --workspace-name mlw-idmodeling-dev \
  -g rg-idmodeling-dev

# 6. OpenAI Service の確認
az cognitiveservices account show \
  --name oai-idmodeling-dev \
  -g rg-idmodeling-dev
```

| # | Verification Item | Result | Notes |
|---|-------------------|--------|-------|
| 1 | All Resources Succeeded | ☐ Pass / ☐ Fail | |
| 2 | Tags Applied (Project, Environment, Owner, Program) | ☐ Pass / ☐ Fail | |
| 3 | Key Vault RBAC Authorization Enabled | ☐ Pass / ☐ Fail | |
| 4 | Key Vault Soft Delete Enabled | ☐ Pass / ☐ Fail | |
| 5 | Storage Account Public Access Disabled | ☐ Pass / ☐ Fail | |
| 6 | ML Workspace Managed VNet Active | ☐ Pass / ☐ Fail | |
| 7 | GPU Cluster Scale Settings (min=0, max=1/2) | ☐ Pass / ☐ Fail | |
| 8 | GPU Cluster Priority = LowPriority | ☐ Pass / ☐ Fail | |
| 9 | Compute Instance Idle Shutdown (30min) | ☐ Pass / ☐ Fail | |
| 10 | OpenAI Public Access Disabled | ☐ Pass / ☐ Fail | |
| 11 | Budget Alert Configured (70%, 90%, 100%) | ☐ Pass / ☐ Fail | |

## 7. Rollback Procedure

デプロイに問題が発生した場合の対処手順。

### リソースグループごと削除（開発環境のみ）

```bash
# ⚠️ 開発環境のみ。本番環境では個別リソースを対処
az group delete --name rg-idmodeling-dev --yes --no-wait
```

### 個別リソースのロールバック

```bash
# 特定のデプロイをロールバック（直前の成功デプロイに戻す）
az deployment group list \
  -g rg-idmodeling-dev \
  --query "[?properties.provisioningState=='Succeeded'] | [0].name" -o tsv
```

## 8. Overall Verdict

- All Gates Passed: ☐ Yes / ☐ No
- Unresolved Issues:

---

> **⚠️ 免責事項**: 本文書は AI（SPReAD Builder）が生成した参考資料です。内容の正確性・完全性は保証されません。公的機関への提出前に、応募者ご自身の責任で内容を精査・修正してください。
