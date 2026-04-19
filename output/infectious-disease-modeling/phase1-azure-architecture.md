# Azure Research Infrastructure Design Document

## 1. Design Overview

### Target Research
AI統合型感染症数理モデルによる流行動態シミュレーションと介入戦略の定量的評価

### Design Principles
1. **AI Foundry First**: AI Foundry で提供可能な機能は GPU VM ではなく AI Foundry を使用
2. **コスト最適化**: SPReAD 予算制約（直接経費500万円）内で最大効果を発揮する設計
3. **セキュリティ**: ネットワーク分離・RBAC・暗号化をデフォルトで適用
4. **再現性**: MLOps パイプラインによる実験の再現性保証
5. **スケーラビリティ**: Compute Cluster の自動スケールと Low-Priority VM の活用

## 2. Architecture Diagram

```mermaid
graph TB
    subgraph "Azure Subscription"
        subgraph "rg-infectious-disease-modeling"
            subgraph "VNet: vnet-research"
                subgraph "Subnet: sn-compute"
                    AML[Azure Machine Learning<br/>Workspace]
                    CC[Compute Cluster<br/>NC A100 v4<br/>0-2 nodes]
                    CI[Compute Instance<br/>Standard_D4as_v5]
                end
                subgraph "Subnet: sn-data"
                    Blob[Azure Blob Storage<br/>Hot + Cool Tier]
                    PE_Blob[Private Endpoint<br/>Blob]
                end
                subgraph "Subnet: sn-security"
                    KV[Azure Key Vault]
                    PE_KV[Private Endpoint<br/>Key Vault]
                end
            end
            
            AOAI[Azure OpenAI Service<br/>GPT-4o]
            AppInsights[Application Insights]
            LogAnalytics[Log Analytics<br/>Workspace]
            Budget[Azure Budget<br/>Alert]
        end
    end
    
    Researcher[Researcher<br/>1名] --> AML
    AML --> CC
    AML --> CI
    AML --> Blob
    AML --> KV
    AML --> AOAI
    AML --> AppInsights
    AppInsights --> LogAnalytics
    
    WHO[WHO GHO API] -.-> Blob
    OWID[OWID GitHub] -.-> Blob
    CDC[CDC FluView API] -.-> Blob
    
    style AML fill:#0078D4,color:#fff
    style CC fill:#FF6F00,color:#fff
    style Blob fill:#0078D4,color:#fff
    style KV fill:#00A36C,color:#fff
    style AOAI fill:#6B3FA0,color:#fff
```

## 3. Resource Configuration

### AI Foundry (Managed AI Services)

| Resource | Service | Model / Capability | Deployment Type | Purpose |
|----------|---------|-------------------|-----------------|---------|
| Azure OpenAI Service | AI Foundry | GPT-4o | Serverless API | サーベイランスレポートからの構造化データ抽出、結果解釈支援 |

> **AI Foundry First Rule 適用判定**: 本研究の主要タスク（GNN、PINN、Neural ODE、RL）はカスタムモデルのフルトレーニングであり、AI Foundry モデルカタログに該当モデルは存在しない。したがって GPU VM（AML Compute Cluster）の使用が正当化される。LLM による支援タスクには Azure OpenAI Service（Serverless API）を使用。

### Compute (Custom Training)

| Resource | Service | SKU | Quantity | Purpose |
|----------|---------|-----|----------|---------|
| Compute Cluster (GPU) | Azure ML Compute | Standard_NC24ads_A100_v4 (1x A100 80GB) | 0–2 ノード (Low-Priority) | GNN・PINN・Neural ODE・RLモデルトレーニング |
| Compute Instance (Dev) | Azure ML Compute | Standard_D4as_v5 (4vCPU, 16GB) | 1台 | 開発・デバッグ・EDA・軽量実験 |

**Low-Priority VM 活用**: トレーニングジョブにはチェックポイント付き Low-Priority VM を使用し、コストを最大60–80%削減。プリエンプション時の自動リトライ設定を有効化。

### Storage

| Resource | Service | SKU | Capacity | Purpose |
|----------|---------|-----|----------|---------|
| Default Blob | Azure Blob Storage | Standard LRS, Hot Tier | 200GB | アクティブデータ（学習データ、モデルチェックポイント） |
| Archive Blob | Azure Blob Storage | Standard LRS, Cool Tier | 300GB | 生データアーカイブ、完了済み実験ログ |

### Network

| Resource | Service | Configuration | Purpose |
|----------|---------|---------------|---------|
| VNet | Azure Virtual Network | 10.0.0.0/16 | ネットワーク分離 |
| sn-compute | Subnet | 10.0.1.0/24 | AML Compute 用 |
| sn-data | Subnet | 10.0.2.0/24 | Storage Private Endpoint 用 |
| sn-security | Subnet | 10.0.3.0/24 | Key Vault Private Endpoint 用 |
| PE-Blob | Private Endpoint | Blob Storage | ストレージへのプライベート接続 |
| PE-KV | Private Endpoint | Key Vault | シークレットへのプライベート接続 |

### Security

| Resource | Service | Configuration | Purpose |
|----------|---------|---------------|---------|
| Key Vault | Azure Key Vault | Standard SKU, Soft Delete 有効 | API キー・接続文字列の安全な管理 |
| Managed Identity | System-assigned | AML Workspace に付与 | パスワードレス認証 |
| RBAC | Microsoft Entra ID | Contributor（研究者）、Reader（レビュアー） | 最小権限アクセス制御 |
| NSG | Network Security Group | Inbound: AML 管理通信のみ許可 | ネットワークアクセス制御 |

### Monitoring

| Resource | Service | Configuration | Purpose |
|----------|---------|---------------|---------|
| Application Insights | Azure Monitor | AML Workspace 連携 | 実験メトリクス・GPU利用率監視 |
| Log Analytics | Azure Monitor | 30日保持 | ログ集約・クエリ |
| Budget Alert | Azure Cost Management | 月額上限 ¥800,000 で警告 | コスト超過防止 |

## 4. Data Flow

```mermaid
flowchart LR
    subgraph "Data Sources"
        WHO[WHO GHO API]
        OWID[OWID GitHub]
        CDC[CDC FluView]
        OxCGRT[Oxford Policy Tracker]
    end
    
    subgraph "Data Ingestion"
        Pipeline[AML Pipeline<br/>Data Ingestion Job]
        AOAI[Azure OpenAI<br/>GPT-4o]
    end
    
    subgraph "Storage"
        Raw[Blob: raw/]
        Processed[Blob: processed/]
        Features[Blob: features/]
    end
    
    subgraph "Training"
        SEIR[SEIR Baseline]
        PINN[PINN / Neural ODE]
        GNN[GNN Model]
        RL[RL Agent]
    end
    
    subgraph "Outputs"
        Registry[Model Registry]
        Results[Blob: results/]
        Paper[論文・レポート]
    end
    
    WHO --> Pipeline
    OWID --> Pipeline
    CDC --> Pipeline
    OxCGRT --> Pipeline
    Pipeline --> Raw
    Pipeline --> AOAI
    AOAI --> Processed
    Raw --> Processed
    Processed --> Features
    Features --> SEIR
    Features --> PINN
    Features --> GNN
    SEIR --> PINN
    PINN --> GNN
    GNN --> RL
    SEIR --> Registry
    PINN --> Registry
    GNN --> Registry
    RL --> Registry
    RL --> Results
    Results --> Paper
```

## 5. Security Design

### Network Isolation
- すべての Azure リソースは VNet 内に配置し、インターネットからの直接アクセスを遮断
- Storage および Key Vault は Private Endpoint 経由でのみアクセス可能
- AML Workspace は Managed VNet オプションを使用

### Access Control
- **Managed Identity**: AML Workspace にシステム割当マネージド ID を付与し、Storage / Key Vault / OpenAI へのアクセスに使用
- **RBAC**: 研究者には `AzureML Data Scientist` ロール、インフラ管理には `Contributor` ロールを付与
- **条件付きアクセス**: Microsoft Entra ID 条件付きアクセスポリシーで MFA を要求

### Data Protection
- **保存時暗号化**: Storage は SSE（Microsoft 管理キー）でデフォルト暗号化
- **転送中暗号化**: TLS 1.2 以上を強制
- **ソフトデリート**: Key Vault および Blob Storage でソフトデリートを有効化

## 6. Scalability Design

### Autoscale Settings
- Compute Cluster: 最小ノード数 0、最大ノード数 2
- アイドル時間 300 秒でスケールダウン
- ジョブキューに基づく自動スケールアップ

### Low-Priority VM 利用
- トレーニングジョブは Low-Priority VM を優先使用（コスト約60–80%削減）
- チェックポイント間隔: 30分ごと
- プリエンプション時の自動リトライ: 最大3回

## 7. Region Selection

| Candidate Region | GPU Availability | Latency | Selection Rationale |
|-----------------|-----------------|---------|---------------------|
| **East US** ✅ | NC A100 v4: 高可用 | 中（日本から ~150ms） | **採用**: A100 GPU の可用性が最も高い。Low-Priority VM の在庫も安定 |
| Japan East | NC A100 v4: 限定的 | 低 (~5ms) | GPU VM の可用性が不安定。バースト的利用には不向き |
| West US 2 | NC A100 v4: 高可用 | 中 (~160ms) | East US と同等だが、OpenAI Service の利用可能モデルが若干限定的 |

**選定理由**: 本研究は公開データ（WHO/OWID/CDC）を使用し、個人情報を含まないため、日本リージョンに限定する必要がない。GPU VM の安定供給を最優先し、East US リージョンを採用する。

## 8. WAF Best Practices Compliance

### 検証サマリー

| 柱 | 適合状況 | 主な適合事項 | 要改善事項 |
|---|---------|-----------|----------|
| 信頼性 | ✅ | チェックポイントによるリカバリ、Low-Priority プリエンプション対策 | — |
| セキュリティ | ✅ | Private Endpoint、Managed Identity、RBAC、暗号化 | — |
| コスト最適化 | ✅ | Low-Priority VM（60–80%削減）、Autoscale 0–2、Cool Tier 活用 | — |
| 運用優秀性 | ✅ | IaC (Bicep)、AML パイプライン、監視 (App Insights) | — |
| パフォーマンス効率 | ✅ | A100 80GB（GNN・PINN に十分）、East US 高可用リージョン | — |

### 参照した WAF Service Guide

| サービス | WAF Service Guide |
|---------|------------------|
| Azure Machine Learning | https://learn.microsoft.com/azure/well-architected/service-guides/azure-machine-learning |
| Azure Blob Storage | https://learn.microsoft.com/azure/well-architected/service-guides/azure-blob-storage |
| Azure Key Vault | https://learn.microsoft.com/azure/well-architected/service-guides/azure-key-vault |
| Azure OpenAI Service | https://learn.microsoft.com/azure/well-architected/service-guides/azure-openai |

---
> **⚠️ 免責事項**: 本文書は AI（SPReAD Builder）が生成した参考資料です。内容の正確性・完全性は保証されません。公的機関への提出前に、応募者ご自身の責任で内容を精査・修正してください。
