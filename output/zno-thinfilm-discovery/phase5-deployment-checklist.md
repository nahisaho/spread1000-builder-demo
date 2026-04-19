# デプロイ手順チェックリスト

## 基本情報

- **プロジェクト名**: znoresearch
- **環境**: dev（初期検証）→ prod（本番運用）
- **リージョン**: japaneast
- **サブスクリプション ID**: （応募者が記入）
- **Bicep テンプレート**: `output/zno-thinfilm-discovery/phase4-iac/`
- **作成日**: 2026-04-19

---

## 1. 前提条件チェック

以下のコマンドで各項目を確認してください。

| # | 前提条件 | 確認コマンド | 状態 | 備考 |
|---|---------|------------|------|------|
| 1 | Azure CLI v2.60+ | `az version` | ◻️ | Version: |
| 2 | Bicep CLI | `az bicep version` | ◻️ | v0.18+ 必須（.bicepparam対応） |
| 3 | Azure にログイン済み | `az account show` | ◻️ | Account: |
| 4 | サブスクリプション選択 | `az account set --subscription <ID>` | ◻️ | ID: |
| 5 | GPU VM クォータ確認 | 下記参照 | ◻️ | NC6s_v3: 必要12 vCPU / 利用可能: |
| 6 | リソースプロバイダー登録 | 下記参照 | ◻️ | |
| 7 | Bicep リント通過 | 下記参照 | ◻️ | Error count: 0 |

### GPU クォータ確認

```bash
az vm list-usage --location japaneast --output table | grep -i "NCv3\|Total Regional"
```

> ⚠️ NC6s_v3 は NCv3 Family に属します。max:2 ノードの場合、12 vCPU が必要です。
> クォータが不足する場合: Azure Portal → サブスクリプション → 使用量 + クォータ → 引き上げ要求

### リソースプロバイダー登録

```bash
# 必要なプロバイダーの登録確認
for provider in Microsoft.MachineLearningServices Microsoft.CognitiveServices \
  Microsoft.Storage Microsoft.KeyVault Microsoft.Insights \
  Microsoft.OperationalInsights Microsoft.Consumption; do
  echo -n "$provider: "
  az provider show -n $provider --query registrationState -o tsv
done
```

未登録のプロバイダーがある場合:
```bash
az provider register --namespace <provider-name>
```

### Bicep リント

```bash
az bicep build --file output/zno-thinfilm-discovery/phase4-iac/main.bicep
```

---

## 2. リソースグループ作成

```bash
# dev 環境
az group create \
  --name rg-znoresearch-dev \
  --location japaneast \
  --tags Project=znoresearch Environment=dev Program=SPReAD1000

# prod 環境（本番時）
az group create \
  --name rg-znoresearch-prod \
  --location japaneast \
  --tags Project=znoresearch Environment=prod Program=SPReAD1000
```

| 項目 | 値 |
|------|---|
| リソースグループ名 | rg-znoresearch-dev |
| リージョン | japaneast |
| 状態 | ◻️ 新規作成 / ◻️ 既存利用 |

---

## 3. What-If 実行（ドライラン）

デプロイ前に変更内容をプレビューします。

```bash
az deployment group what-if \
  --resource-group rg-znoresearch-dev \
  --template-file output/zno-thinfilm-discovery/phase4-iac/main.bicep \
  --parameters output/zno-thinfilm-discovery/phase4-iac/parameters/dev.bicepparam
```

| 操作 | リソース数 |
|------|----------|
| Create | |
| Modify | |
| Delete | |
| NoChange | |

- ⚠️ 予期しない削除: ◻️ なし / ◻️ あり（詳細: ）
- ユーザー承認: ◻️ 取得済み（承認日時: ）

### 想定される作成リソース

| # | リソース名 | リソースタイプ | 用途 |
|---|-----------|-------------|------|
| 1 | log-znoresearch-dev | Log Analytics Workspace | ログ集約 |
| 2 | appi-znoresearch-dev | Application Insights | テレメトリ |
| 3 | stznoresearchdev | Storage Account | 研究データ |
| 4 | kv-znoresearch-dev | Key Vault | シークレット管理 |
| 5 | oai-znoresearch-dev | Azure OpenAI Service | 論文マイニング |
| 6 | mlw-znoresearch-dev | ML Workspace | 研究基盤 |
| 7 | cc-gpu-v100 | AML Compute Cluster (GPU) | MatterGen/MatterSim |
| 8 | cc-cpu-d16 | AML Compute Cluster (CPU) | 前処理・解析 |
| 9 | ci-dev | AML Compute Instance | 開発環境 |
| 10 | budget-znoresearch-dev | Budget | コスト管理 |

---

## 4. デプロイ実行

```bash
DEPLOY_NAME="deploy-znoresearch-$(date +%Y%m%d-%H%M%S)"

az deployment group create \
  --name $DEPLOY_NAME \
  --resource-group rg-znoresearch-dev \
  --template-file output/zno-thinfilm-discovery/phase4-iac/main.bicep \
  --parameters output/zno-thinfilm-discovery/phase4-iac/parameters/dev.bicepparam \
  --verbose
```

| 項目 | 値 |
|------|---|
| デプロイ名 | deploy-znoresearch-YYYYMMDD-HHMMSS |
| 開始時刻 | |
| 完了時刻 | |
| ProvisioningState | ◻️ Succeeded / ◻️ Failed |
| エラー | |

> ⏱ AML Workspace + Managed VNet の初回デプロイは 15〜30 分かかることがあります。

### デプロイ結果確認

```bash
az deployment group show \
  --resource-group rg-znoresearch-dev \
  --name $DEPLOY_NAME \
  --query "properties.{State:provisioningState, Duration:duration, Outputs:outputs}" \
  --output json
```

---

## 5. OIDC フェデレーション設定（CI/CD 用）

GitHub Actions から Azure にデプロイするための OIDC 認証を設定します。

### Step 5.1: Entra ID アプリ登録

```bash
az ad app create --display-name "spread-znoresearch-github-deploy"

APP_ID=$(az ad app list --display-name "spread-znoresearch-github-deploy" \
  --query "[0].appId" -o tsv)

az ad sp create --id $APP_ID
```

### Step 5.2: フェデレーテッド資格情報の追加

```bash
# main ブランチ用
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "github-main-branch",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:<YOUR_ORG>/<YOUR_REPO>:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"],
  "description": "GitHub Actions - main branch deployment"
}'

# Pull Request 用
az ad app federated-credential create --id $APP_ID --parameters '{
  "name": "github-pull-request",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:<YOUR_ORG>/<YOUR_REPO>:pull_request",
  "audiences": ["api://AzureADTokenExchange"],
  "description": "GitHub Actions - PR validation"
}'
```

> ⚠️ `<YOUR_ORG>/<YOUR_REPO>` を実際のリポジトリに置き換えてください。

### Step 5.3: RBAC ロール割り当て

```bash
SUBSCRIPTION_ID=$(az account show --query id -o tsv)
SP_OBJECT_ID=$(az ad sp show --id $APP_ID --query id -o tsv)

# リソースグループスコープで Contributor（最小権限）
az role assignment create \
  --assignee-object-id $SP_OBJECT_ID \
  --assignee-principal-type ServicePrincipal \
  --role "Contributor" \
  --scope "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/rg-znoresearch-dev"
```

### Step 5.4: GitHub Secrets/Variables 設定

GitHub リポジトリ → Settings → Secrets and variables → Actions で設定:

**Secrets**:

| Name | 取得コマンド |
|------|------------|
| `AZURE_CLIENT_ID` | `echo $APP_ID` |
| `AZURE_TENANT_ID` | `az account show --query tenantId -o tsv` |
| `AZURE_SUBSCRIPTION_ID` | `az account show --query id -o tsv` |

**Variables**:

| Name | Value |
|------|-------|
| `RESOURCE_GROUP` | `rg-znoresearch-dev` |

| # | 項目 | 状態 |
|---|------|------|
| 1 | Entra ID アプリ登録作成 | ◻️ |
| 2 | フェデレーテッド資格情報追加 | ◻️ |
| 3 | RBAC ロール割り当て | ◻️ |
| 4 | GitHub Secret: AZURE_CLIENT_ID | ◻️ |
| 5 | GitHub Secret: AZURE_TENANT_ID | ◻️ |
| 6 | GitHub Secret: AZURE_SUBSCRIPTION_ID | ◻️ |
| 7 | GitHub Variable: RESOURCE_GROUP | ◻️ |

---

## 6. デプロイ後検証

### 6.1 リソース一覧確認

```bash
az resource list \
  --resource-group rg-znoresearch-dev \
  --output table
```

### 6.2 タグ検証

```bash
az resource list \
  --resource-group rg-znoresearch-dev \
  --query "[].{Name:name, Type:type, Tags:tags}" \
  --output table
```

### 6.3 ML Workspace 確認

```bash
az ml workspace show \
  --name mlw-znoresearch-dev \
  --resource-group rg-znoresearch-dev \
  --query "{Name:name, State:provisioning_state, Storage:storage_account, KeyVault:key_vault}"
```

### 6.4 Compute Cluster 確認

```bash
az ml compute list \
  --workspace-name mlw-znoresearch-dev \
  --resource-group rg-znoresearch-dev \
  --output table

# GPU クラスタ詳細
az ml compute show \
  --name cc-gpu-v100 \
  --workspace-name mlw-znoresearch-dev \
  --resource-group rg-znoresearch-dev \
  --query "{Name:name, VMSize:size, Min:min_instances, Max:max_instances, Priority:vm_priority, IdleTimeout:idle_time_before_scale_down}"
```

### 6.5 Key Vault 確認

```bash
az keyvault show \
  --name kv-znoresearch-dev \
  --query "{Name:name, RbacAuth:properties.enableRbacAuthorization, SoftDelete:properties.enableSoftDelete, PurgeProtect:properties.enablePurgeProtection}"
```

### 6.6 Storage Account 確認

```bash
az storage account show \
  --name stznoresearchdev \
  --resource-group rg-znoresearch-dev \
  --query "{Name:name, HttpsOnly:enableHttpsTrafficOnly, MinTls:minimumTlsVersion, PublicAccess:allowBlobPublicAccess, SharedKey:allowSharedKeyAccess}"
```

### 6.7 Budget 確認

```bash
az consumption budget list \
  --resource-group rg-znoresearch-dev \
  --output table
```

### 検証結果

| # | 検証項目 | 結果 | 備考 |
|---|---------|------|------|
| 1 | 全リソースが Succeeded | ◻️ Pass / ◻️ Fail | |
| 2 | タグ付与（Project/Environment/Owner/Program） | ◻️ Pass / ◻️ Fail | |
| 3 | ネットワーク分離（Managed VNet） | ◻️ Pass / ◻️ Fail | |
| 4 | Key Vault RBAC + Soft Delete | ◻️ Pass / ◻️ Fail | |
| 5 | ML Workspace 正常起動 | ◻️ Pass / ◻️ Fail | |
| 6 | Compute Cluster スケール設定（min:0） | ◻️ Pass / ◻️ Fail | |
| 7 | Storage Account セキュリティ設定 | ◻️ Pass / ◻️ Fail | |
| 8 | Budget アラート設定 | ◻️ Pass / ◻️ Fail | |

---

## 7. トラブルシューティング

### エラー診断コマンド

```bash
# デプロイエラー詳細
az deployment group show \
  --resource-group rg-znoresearch-dev \
  --name $DEPLOY_NAME \
  --query "properties.error"

# 失敗したオペレーション一覧
az deployment operation group list \
  --resource-group rg-znoresearch-dev \
  --name $DEPLOY_NAME \
  --query "[?properties.provisioningState=='Failed'].{Resource:properties.targetResource.resourceType, Error:properties.statusMessage.error.message}" \
  --output table
```

### よくあるエラーと対処法

| エラー | 原因 | 対処 |
|--------|------|------|
| QuotaExceeded | GPU vCPU クォータ不足 | Azure Portal でクォータ引き上げ申請 |
| SkuNotAvailable | VM SKU が Japan East で利用不可 | `az vm list-skus --location japaneast` で確認 |
| AuthorizationFailed | 権限不足 | Contributor ロール割り当てを確認 |
| Conflict | リソース名の重複（グローバル一意） | Storage/Key Vault 名を変更 |
| InvalidTemplate | Bicep テンプレートエラー | `az bicep build` で再コンパイル |

---

## 8. ロールバック手順

### 部分的な再デプロイ

```bash
# 特定モジュールのみ再デプロイ（増分モード）
az deployment group create \
  --resource-group rg-znoresearch-dev \
  --template-file output/zno-thinfilm-discovery/phase4-iac/main.bicep \
  --parameters output/zno-thinfilm-discovery/phase4-iac/parameters/dev.bicepparam \
  --mode Incremental
```

### 完全ロールバック（⚠️ データ消失注意）

```bash
# ⚠️ すべてのリソースとデータが削除されます — 要確認
az group delete --name rg-znoresearch-dev --yes --no-wait
```

### デプロイ履歴からの復元

```bash
az deployment group list \
  --resource-group rg-znoresearch-dev \
  --query "sort_by([], &properties.timestamp) | [-5:].{Name:name, State:properties.provisioningState, Time:properties.timestamp}" \
  --output table
```

---

## 9. 総合判定

- 全ゲート通過: ◻️ はい / ◻️ いいえ
- 未解決の問題:
- 次のステップ:
  - ◻️ ML Workspace で MatterGen/MatterSim パイプラインのテスト実行
  - ◻️ prod 環境へのデプロイ

---

> **⚠️ 免責事項**: 本文書は AI（SPReAD Builder）が生成した参考資料です。内容の正確性・完全性は保証されません。公的機関への提出前に、応募者ご自身の責任で内容を精査・修正してください。
