# Azure Research Infrastructure Design Document

## 1. Design Overview

### Target Research
AI駆動型レアメタルフリーZnO系薄膜材料の探索と実験検証 — MatterGen/MatterSimを活用した研究空白領域からの新物質創出

### Design Principles
1. **研究フェーズ適応型**: 前半（AI計算集約）と後半（実験データ解析）で計算リソースを動的に調整
2. **コスト最適化**: SPReAD直接経費500万円の制約下で、Spot VM・オートスケール・ストレージ階層を活用
3. **セキュリティバイデザイン**: Managed VNet分離、Private Endpoint、Managed Identity によるゼロトラスト設計
4. **再現性**: IaC（Bicep）+ MLOpsパイプラインによる実験の完全再現性確保
5. **シンプルさ**: 研究者1名運用を前提に、最小限のサービス構成で最大効果を実現

## 2. Architecture Diagram

```mermaid
graph TB
    subgraph "Azure Subscription"
        subgraph "Resource Group: rg-zno-research"
            subgraph "Managed VNet (Azure ML)"
                AML["Azure Machine Learning<br/>Workspace"]
                
                subgraph "Compute"
                    GPU_Cluster["Compute Cluster<br/>NC6s_v3 (V100 16GB)<br/>min:0 / max:2"]
                    CPU_Cluster["Compute Cluster<br/>D16s_v5<br/>min:0 / max:4"]
                    CI["Compute Instance<br/>DS11_v2<br/>(開発用)"]
                end
                
                subgraph "AI Services"
                    AOAI["Azure OpenAI Service<br/>GPT-4o"]
                    MG["MatterGen<br/>(Azure AI Foundry)"]
                    MS["MatterSim<br/>(Azure AI Foundry)"]
                end
            end
            
            subgraph "Data Layer"
                Blob["Azure Blob Storage<br/>(LRS, Hot/Cool tiering)"]
                ADLS["Azure Data Lake Storage Gen2<br/>(実験データレイク)"]
            end
            
            subgraph "Security & Governance"
                KV["Azure Key Vault"]
                EntraID["Microsoft Entra ID<br/>(RBAC)"]
                Monitor["Azure Monitor<br/>+ Log Analytics"]
                Budget["Azure Budget<br/>(¥5M cap)"]
            end
        end
    end

    Researcher["研究者"] -->|"Azure ML Studio"| AML
    AML --> GPU_Cluster
    AML --> CPU_Cluster
    AML --> CI
    AML -->|"Private Endpoint"| Blob
    AML -->|"Private Endpoint"| KV
    AML --> AOAI
    GPU_Cluster --> MG
    GPU_Cluster --> MS
    GPU_Cluster -->|"モデル出力"| Blob
    CPU_Cluster -->|"論文マイニング"| AOAI
    Blob --> ADLS
    Monitor --> AML
    Monitor --> GPU_Cluster
```

## 3. Resource Configuration

### Compute

| Resource | Service | SKU | 数量 | 用途 | 月間見積もり |
|----------|---------|-----|------|------|------------|
| GPU Compute Cluster | AML Compute | Standard_NC6s_v3 (V100 16GB) | min:0 / max:2 | MatterGen推論、MatterSimシミュレーション | Spot: ~¥150/h × 利用時間 |
| CPU Compute Cluster | AML Compute | Standard_D16s_v5 (16vCPU, 64GB) | min:0 / max:4 | 論文マイニング前処理、データ解析 | Spot: ~¥60/h × 利用時間 |
| Compute Instance | AML Compute Instance | Standard_DS11_v2 (2vCPU, 14GB) | 1台 | 開発・デバッグ・可視化 | ~¥15,000/月（idle shutdown有） |

**GPU VM選定理由**:
- MatterGen推論: VRAM 8GB以上推奨 → V100 (16GB) で十分。A100は過剰スペック
- MatterSim計算: 標準的なMLポテンシャル評価 → V100で高速実行可能
- NC6s_v3は Japan East で可用性が高く、コストパフォーマンスに優れる
- Spot VMを優先利用（最大60%割引）。チェックポイント機能で中断に対応

### Storage

| Resource | Service | SKU | 容量 | 用途 |
|----------|---------|-----|------|------|
| 研究データストア | Azure Blob Storage | Standard LRS / Hot | 200 GB | MatterGen生成構造、MatterSim計算結果、実験データ |
| アーカイブストア | Azure Blob Storage | Standard LRS / Cool | 300 GB | 完了済み実験データ、中間生成物のアーカイブ |
| AML デフォルトストア | Azure Data Lake Storage Gen2 | Standard LRS | 50 GB | AMLワークスペースメタデータ、MLパイプラインアーティファクト |

**ストレージ設計**:
- ライフサイクルポリシー: 30日アクセスなし → Hot → Cool 自動移行
- Soft delete: 7日間有効（誤削除対策）
- バージョニング: 有効（実験結果の再現性確保）

### AI Services

| Resource | Service | SKU/Model | 用途 |
|----------|---------|-----------|------|
| Azure OpenAI | Azure OpenAI Service | GPT-4o (Standard) | 論文マイニング・研究空白領域分析 |
| MatterGen | Azure AI Foundry | MatterGen v1 | ZnO系新規結晶構造の条件付き生成 |
| MatterSim | Azure AI Foundry | MatterSim v1 | 生成構造の安定性・物性高速評価 |

**MatterGen/MatterSimの利用形態**:
- Azure AI Foundry からモデルをAMLワークスペースにデプロイ
- AML Compute Cluster（GPU）上でバッチ推論パイプラインとして実行
- 代替: GitHub OSSリポジトリからローカルインストールも可能

### Network

| Resource | Service | Configuration | 用途 |
|----------|---------|---------------|------|
| Managed VNet | AML Managed VNet | Workspace-managed | ワークスペース全体のネットワーク分離 |
| Private Endpoint (Storage) | Private Endpoint | Blob / DFS | ストレージへのプライベート接続 |
| Private Endpoint (Key Vault) | Private Endpoint | Vault | シークレット管理のプライベート接続 |
| Private Endpoint (OpenAI) | Private Endpoint | OpenAI account | OpenAIサービスのプライベート接続 |

### Security

| Resource | Service | Configuration | 用途 |
|----------|---------|---------------|------|
| Key Vault | Azure Key Vault | Standard, Soft delete enabled | APIキー・接続文字列の安全管理 |
| Managed Identity | System-assigned MI | AML Workspace, Compute | サービス間認証（キーレス） |
| RBAC | Microsoft Entra ID | Owner(1名のみ) | 最小権限アクセス制御 |
| Budget Alert | Azure Budget | ¥5,000,000 上限 + 70%/90% アラート | コスト超過防止 |

## 4. Data Flow

```mermaid
flowchart LR
    subgraph "Phase 1: 研究空白領域発見"
        Papers["論文DB<br/>(Scopus/WoS)"] --> LLM["Azure OpenAI<br/>GPT-4o"]
        LLM --> WhiteSpace["研究空白領域<br/>レポート"]
    end

    subgraph "Phase 2: AI候補物質探索"
        WhiteSpace --> MG["MatterGen<br/>(条件付き生成)"]
        MG --> Candidates["候補構造<br/>(CIF files)"]
        Candidates --> MSim["MatterSim<br/>(安定性評価)"]
        MSim --> Ranked["ランキング済み<br/>候補リスト"]
    end

    subgraph "Phase 3: 精密計算"
        Ranked --> DFT["DFT計算<br/>(VASP/QE)"]
        DFT --> Props["電子構造<br/>物性データ"]
    end

    subgraph "Phase 4-5: 実験検証"
        Props --> Exp["スパッタリング<br/>成膜実験"]
        Exp --> BO["ベイズ最適化<br/>(BoTorch)"]
        BO --> Eval["膜特性評価<br/>(XRD/SEM)"]
        Eval --> Paper["論文投稿"]
    end

    Candidates --> Blob["Azure Blob<br/>Storage"]
    Ranked --> Blob
    Props --> Blob
    Eval --> Blob
```

## 5. Security Design

### Network Isolation
- **AML Managed VNet**: ワークスペースレベルでのマネージドVNet分離を採用
- **Outbound Mode**: `AllowOnlyApprovedOutbound`（承認済みアウトバウンドのみ許可）
- **Public IP無効**: Compute Cluster/Instance で `enableNodePublicIp: false`
- **SSH無効**: Compute Cluster の公開SSHポートを無効化

### Access Control
- **RBAC**: 研究者1名 → Owner ロールをワークスペースに付与。追加メンバーはReader
- **Managed Identity**: System-assigned MI を Compute / AML Workspace に設定
- **ローカル認証無効**: AML Compute のローカル認証を無効化
- **Shared Key無効**: Storage Account の共有キー認証を無効化

### Data Protection
- **暗号化**: SSE（サービス側暗号化）+ TLS 1.2+（転送中暗号化）
- **CMK**: 本研究ではMicrosoft管理キー（MMK）で十分（機密データなし）
- **Soft Delete**: Blob Storage 7日間、Key Vault 90日間
- **匿名アクセス無効**: Blob コンテナの匿名読み取りアクセスを無効化

## 6. Scalability Design

### Autoscale Settings

| クラスタ | 最小ノード | 最大ノード | スケールダウン待機 |
|---------|----------|----------|-----------------|
| GPU Cluster (NC6s_v3) | 0 | 2 | 10分 |
| CPU Cluster (D16s_v5) | 0 | 4 | 10分 |

- **最小ノード0**: アイドル時のコストをゼロに
- **スケールダウン待機10分**: ジョブ間の不要な再起動を回避

### Spot VM Utilization
- **GPU Cluster**: Spot VM を優先利用（最大60%コスト削減）
- **対中断戦略**: PyTorchチェックポイントを10エポックごとに保存。中断時は最新チェックポイントから再開
- **CPU Cluster**: Spot VM 利用。論文マイニングは冪等ジョブとして設計

### Compute Instance
- **Idle Shutdown**: 30分アイドルで自動シャットダウン
- **スケジュール**: 平日9:00-21:00のみ自動起動（オプション）

## 7. Region Selection

| 候補リージョン | GPU可用性 | レイテンシ | 選定理由 |
|-------------|-----------|----------|---------|
| **Japan East** ✅ | NC6s_v3: ✅ 利用可 | 最低（国内） | **第1候補**: 国内リージョン、GPUが利用可能、データ主権 |
| East US | NC6s_v3: ✅ 利用可 | 中（~150ms） | フォールバック: Japan East でGPUクォータが不足する場合 |
| Japan West | NC6s_v3: ⚠️ 限定的 | 低 | 非推奨: GPU VMの可用性が限定的 |

**選定**: **Japan East** を採用。理由:
1. NC6s_v3 (V100) の可用性が確認済み
2. 研究データの国内保持（データ主権）
3. Azure OpenAI Service の Japan East 可用性
4. レイテンシ最小化

## 8. MLOps Pipeline Design

```mermaid
flowchart TB
    subgraph "Azure ML Pipeline"
        Step1["Step 1: データ準備<br/>(論文メタデータ取得)"]
        Step2["Step 2: 研究空白領域分析<br/>(GPT-4o)"]
        Step3["Step 3: MatterGen生成<br/>(条件付き構造生成)"]
        Step4["Step 4: MatterSim評価<br/>(安定性スクリーニング)"]
        Step5["Step 5: 結果集約<br/>(ランキング・可視化)"]
    end

    Step1 --> Step2 --> Step3 --> Step4 --> Step5

    subgraph "Experiment Tracking"
        MLflow["MLflow<br/>(AML統合)"]
    end

    Step3 --> MLflow
    Step4 --> MLflow
    Step5 --> MLflow
```

- **パイプライン管理**: Azure ML Pipeline（SDK v2）でステップを定義
- **実験追跡**: MLflow でパラメータ・メトリクス・生成構造を自動記録
- **モデルレジストリ**: ファインチューニング済みモデルをAML Model Registryに登録
- **環境**: AML Curated Environment（PyTorch + CUDA）をベースにカスタム依存関係を追加

## 9. Monitoring & Observability

| 監視対象 | メトリクス | アラート閾値 |
|---------|----------|------------|
| GPU使用率 | GPU Memory / GPU Utilization | < 20%（過剰スペック警告） |
| コスト | 日次累積コスト | 70% / 90% of ¥5M |
| ストレージ | 使用量 / トランザクション数 | > 400 GB |
| Compute | ノード状態 / ジョブ失敗率 | 失敗率 > 10% |
| OpenAI | トークン消費量 / レート制限 | 日次上限の80% |

- **Azure Monitor**: リソースメトリクスの統合ダッシュボード
- **Log Analytics**: 診断ログの集約・クエリ
- **Application Insights**: AML Online Endpoint（使用する場合）のテレメトリ

## 10. WAF Best Practices Compliance

### 検証サマリー

| 柱 | 適合状況 | 主な適合事項 | 備考 |
|---|---------|-----------|------|
| 信頼性 | ✅ | チェックポイント設計、Soft Delete、LRS | 単一研究者利用のため AZ 冗長は過剰 |
| セキュリティ | ✅ | Managed VNet、Private Endpoint、MI、RBAC | 機密データなしのため CMK は不要 |
| コスト最適化 | ✅ | Spot VM、min:0 autoscale、ストレージ階層化、Budget alert | SPReAD ¥5M制約内 |
| 運用優秀性 | ✅ | IaC(Bicep)、MLOps Pipeline、MLflow、Azure Monitor | 研究者1名でも運用可能な設計 |
| パフォーマンス効率 | ✅ | V100選定根拠明確、同一リージョン配置、GPU監視 | A100は過剰スペック |

### 詳細チェックリスト

#### 信頼性
- [x] Checkpointing: PyTorch チェックポイントを10エポックごとに保存
- [x] Recovery Strategy: AML ワークスペース + 依存リソースの再デプロイはBicepで即時復旧可能
- [x] Data Redundancy: LRS（ローカル冗長ストレージ）— コスト重視のため ZRS は見送り
- [x] Soft Delete: Blob Storage 7日間有効
- [ ] Availability Zones: 単一研究者・非プロダクション環境のため AZ 冗長は適用外

#### セキュリティ
- [x] Network Isolation: AML Managed VNet
- [x] Private Endpoint: Storage / Key Vault / OpenAI
- [x] Managed Identity: System-assigned MI
- [x] RBAC Least Privilege: Owner 1名のみ
- [x] Data Exfiltration Prevention: AllowOnlyApprovedOutbound
- [x] Public SSH Port Disabled
- [x] No Public IP: enableNodePublicIp: false
- [x] Local Auth Disabled
- [x] Encryption: SSE + TLS 1.2+
- [x] Storage Anonymous Access Disabled
- [x] Storage Shared Key Disabled

#### コスト最適化
- [x] Right-Sized Resources: V100 (MatterGen/MatterSim) — A100は過剰
- [x] Idle Shutdown: Compute Instance 30分
- [x] Autoscale: Cluster min:0
- [x] Spot VM Usage: GPU/CPU Cluster ともにSpot優先
- [x] Storage Tiering: Hot/Cool ライフサイクル管理
- [x] Budget Guardrails: ¥5,000,000 上限 + 70%/90% アラート
- [x] SPReAD Budget Constraint: ✅ 適合

#### 運用優秀性
- [x] MLOps Pipeline: AML Pipeline SDK v2
- [x] IaC: Bicep テンプレート
- [x] Model Registry: AML Model Registry + MLflow
- [x] Monitoring: Azure Monitor + Log Analytics
- [x] Curated Environments: AML PyTorch Curated Environment
- [x] Resource Logs: 診断設定でLog Analyticsへ転送

#### パフォーマンス効率
- [x] Compute Selection: V100選定根拠を文書化（VRAM 16GB ≥ MatterGen要件8GB）
- [x] Region Optimization: Compute / Storage 同一リージョン（Japan East）
- [x] GPU Utilization: Azure Monitor でGPUメモリ・コア使用率を監視
- [x] Autoscale: Cluster オートスケール有効

### 参照した WAF Service Guide

| サービス | WAF Service Guide |
|---------|------------------|
| Azure Machine Learning | https://learn.microsoft.com/azure/well-architected/service-guides/azure-machine-learning |
| Azure Blob Storage | https://learn.microsoft.com/azure/well-architected/service-guides/azure-blob-storage |
| Azure Key Vault | https://learn.microsoft.com/azure/well-architected/service-guides/azure-key-vault |
| Azure Virtual Network | https://learn.microsoft.com/azure/well-architected/service-guides/azure-virtual-network |

---
> **⚠️ 免責事項**: 本文書は AI（SPReAD Builder）が生成した参考資料です。内容の正確性・完全性は保証されません。公的機関への提出前に、応募者ご自身の責任で内容を精査・修正してください。
