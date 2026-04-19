# Azure Cost Estimate

## 1. Estimate Overview

- **Target Research**: AI駆動型レアメタルフリーZnO系薄膜材料の探索と実験検証
- **Estimate Date**: 2026-04-19
- **Research Period**: 約180日間（交付決定日～2027年1月6日）
- **Exchange Rate**: 1 USD = 158.62 JPY（2026-04-19 exchangerate-api.com TTMレート）
- **Price Source**: Azure Retail Prices API (`prices.azure.com`) 2026-04-19取得

## 2. Cost Breakdown by Resource

### Compute

| Resource Name | SKU | 数量 | 月間利用時間 | 単価/hr (USD) | 月額 (USD) | 月額 (JPY) |
|--------------|-----|------|------------|--------------|----------|----------|
| GPU Cluster (Spot) | NC6s_v3 (V100 16GB) | max:2 | 200h (合計) | $0.775 (Spot) | $155.00 | ¥24,586 |
| GPU Cluster (PAYG予備) | NC6s_v3 (V100 16GB) | max:2 | 20h (Spot回収時) | $4.194 (PAYG) | $83.88 | ¥13,304 |
| CPU Cluster (Spot) | D16s_v5 | max:4 | 100h (合計) | $0.183 (Spot) | $18.33 | ¥2,909 |
| Compute Instance | DS11_v2 | 1台 | 120h (平日6h×20日) | $0.229 (PAYG) | $27.48 | ¥4,360 |

**Compute 月額合計**: $284.69 / ¥45,159

**利用時間の根拠**:
- GPU 200h/月: MatterGen生成(~50h) + MatterSim評価(~50h) + DFT補助(~50h) + 開発・デバッグ(~50h)
- GPU PAYG 20h/月: Spot VM回収時のフォールバック（推定10%発生率）
- CPU 100h/月: 論文マイニング前処理・データ整形
- Compute Instance 120h/月: 平日6時間×20日（idle shutdown 30分で自動停止）

### Storage

| Resource Name | SKU | 容量 | 単価/GB/月 (USD) | 月額 (USD) | 月額 (JPY) |
|--------------|-----|------|-----------------|----------|----------|
| Blob Storage (Hot) | Hot LRS | 200 GB | $0.020 | $4.00 | ¥635 |
| Blob Storage (Cool) | Cool LRS | 300 GB | $0.010 (推定) | $3.00 | ¥476 |
| ADLS Gen2 | Hot LRS | 50 GB | $0.020 | $1.00 | ¥159 |
| Storage Operations | - | - | - | $2.00 | ¥317 |

**Storage 月額合計**: $10.00 / ¥1,587

### AI Services

| Resource Name | SKU | 月間利用量 | 単価 (USD) | 月額 (USD) | 月額 (JPY) |
|--------------|-----|----------|----------|----------|----------|
| Azure OpenAI GPT-4o (Input) | Standard | 1,000万 tokens/月 | $0.0025/1K tokens | $25.00 | ¥3,966 |
| Azure OpenAI GPT-4o (Output) | Standard | 300万 tokens/月 | $0.010/1K tokens | $30.00 | ¥4,759 |

**AI Services 月額合計**: $55.00 / ¥8,725

**トークン見積もり根拠**:
- 論文マイニング: ~3,000件の論文抄録（平均300 tokens）= 900K input tokens
- 研究空白領域分析: 繰り返し分析・要約 = ~9,000K input tokens
- Output: 分析レポート・構造化データ = ~3,000K tokens
- 主に Phase 1（1ヶ月目）に集中利用

### Network

| Resource Name | 項目 | 月間転送量 | 単価 (USD) | 月額 (USD) | 月額 (JPY) |
|--------------|------|----------|----------|----------|----------|
| データ転送（送信） | Outbound | 50 GB | $0.12/GB (最初5GBは無料) | $5.40 | ¥857 |
| Private Endpoint | 3 endpoints | - | $0.01/hr × 3 | $21.60 | ¥3,427 |

**Network 月額合計**: $27.00 / ¥4,284

### Other

| Resource Name | 項目 | 月額 (USD) | 月額 (JPY) |
|--------------|------|----------|----------|
| Key Vault | Operations (~1,000/月) | $0.03 | ¥5 |
| Azure Monitor | Log Ingestion (~5 GB/月) | $11.50 | ¥1,824 |
| Azure ML Workspace | 基本料金 | $0.00 | ¥0 (無料) |
| Azure Budget | アラート | $0.00 | ¥0 (無料) |

**Other 月額合計**: $11.53 / ¥1,829

## 3. Cost Summary

### 月額コスト

| カテゴリ | 月額 (USD) | 月額 (JPY) |
|---------|----------|----------|
| Compute | $284.69 | ¥45,159 |
| Storage | $10.00 | ¥1,587 |
| AI Services | $55.00 | ¥8,725 |
| Network | $27.00 | ¥4,284 |
| Other | $11.53 | ¥1,829 |
| **月額合計（通常）** | **$388.22** | **¥61,584** |

### フェーズ別利用パターン

| フェーズ | 期間 | GPU利用 | CPU利用 | OpenAI | 月額見積 (JPY) |
|---------|------|---------|---------|--------|-------------|
| Phase 1: 環境構築・論文マイニング | 1ヶ月目 | 低 (50h) | 高 (150h) | 高 (全量) | ¥55,000 |
| Phase 2: MatterGen/MatterSim | 2-3ヶ月目 | 高 (300h) | 低 (30h) | 低 | ¥80,000 |
| Phase 3: DFT精密計算 | 3-4ヶ月目 | 中 (150h) | 中 (50h) | なし | ¥50,000 |
| Phase 4: 実験データ解析 | 4-5ヶ月目 | 低 (50h) | 中 (80h) | 低 | ¥30,000 |
| Phase 5: 論文執筆・まとめ | 5-6ヶ月目 | 低 (20h) | 低 (30h) | 中 | ¥25,000 |

### 総額見積もり

| 期間 | 金額 (USD) | 金額 (JPY) |
|------|----------|----------|
| 月額（通常） | $388 | ¥61,584 |
| 月額（ピーク: Phase 2） | $505 | ¥80,000 |
| **研究期間総額（6ヶ月）** | **$1,514** | **¥240,000** |

## 4. Cost Optimization Options

### Option A: Spot VM Utilization（採用 ✅）

| 項目 | 通常価格/hr | Spot価格/hr | 節約額/hr | 節約率 |
|------|-----------|-----------|---------|--------|
| NC6s_v3 (V100) | $4.194 | $0.775 | $3.419 | 81.5% |
| D16s_v5 | $0.992 | $0.183 | $0.809 | 81.5% |

**リスク**: Spot VMは回収（プリエンプション）の可能性あり。PyTorchチェックポイント保存で対応。
**効果**: 全期間で Spot 利用により **推定 ¥700,000 以上を節約**。

### Option B: Compute Instance Idle Shutdown（採用 ✅）

| 設定 | 効果 |
|------|------|
| 30分アイドルで自動停止 | 非利用時間のコストゼロ化 |
| 想定利用: 平日6h×20日 = 120h/月 | 24h×30日=720h → 120hに削減（83%削減） |

### Option C: ストレージライフサイクル管理（採用 ✅）

| ルール | 効果 |
|--------|------|
| 30日アクセスなし → Hot → Cool 自動移行 | Cool料金は Hot の約50%（$0.010 vs $0.020/GB） |
| 研究終了後 → Archive | Archive料金は $0.002/GB（Hot の10%） |

### Option D: 予約インスタンス（不採用）

| 項目 | PAYG | RI 1年 | 節約率 |
|------|------|--------|--------|
| NC6s_v3 | $4.194/hr | (要確認) | - |

**不採用理由**: 6ヶ月の研究期間に対して1年RIは過剰。Spot VM の方がコスト効率が高い。

## 5. SPReAD 予算整合

### 直接経費内訳

| 費目 | 金額 (JPY) | 備考 |
|------|----------|------|
| Azure 計算リソース（GPU/CPU VM） | ¥180,000 | Spot VM中心 |
| Azure AI Services（OpenAI） | ¥15,000 | 論文マイニング |
| Azure Storage / Network / Other | ¥45,000 | Blob + PE + Monitor |
| **Azure 小計** | **¥240,000** | |
| 実験消耗品（ターゲット材料等） | ¥500,000 | スパッタリング用 |
| 分析費用（XRD, SEM等） | ¥300,000 | 外部委託分析 |
| 論文投稿費（APC） | ¥300,000 | Open Access |
| DFT計算（学外スパコン利用料） | ¥200,000 | VASP/QE計算 |
| その他（データベース利用料等） | ¥100,000 | Scopus等 |
| **直接経費合計** | **¥1,640,000** | |

### 予算適合性

| 項目 | 予算上限 | 見積額 | 差額 | 判定 |
|------|---------|--------|------|------|
| 直接経費 | ¥5,000,000 | ¥1,640,000 | ¥3,360,000 余裕 | ✅ |
| 間接経費 (30%) | ¥1,500,000 | ¥492,000 | ¥1,008,000 余裕 | ✅ |
| 総額 | ¥6,500,000 | ¥2,132,000 | ¥4,368,000 余裕 | ✅ |

**✅ SPReAD 予算上限（直接経費500万円）に対し、大幅な余裕あり。**

> **💡 予算に余裕がある場合の活用案**:
> 1. GPU VMをA100にアップグレード（MatterGenのファインチューニングが可能に）: +¥300,000
> 2. 実験検証の対象組成数を増やす（成膜回数増加）: +¥500,000
> 3. 国際学会参加費（成果発表）: +¥300,000
> 4. 追加のDFT計算時間購入: +¥200,000

## 6. 価格検証ステータス

| 項目 | ステータス | 取得源 |
|------|----------|--------|
| NC6s_v3 PAYG | ✅ 検証済 | Azure Retail Prices API ($4.194/hr) |
| NC6s_v3 Spot | ✅ 検証済 | Azure Retail Prices API ($0.775/hr) |
| D16s_v5 PAYG | ✅ 検証済 | Azure Retail Prices API ($0.992/hr) |
| D16s_v5 Spot | ✅ 検証済 | Azure Retail Prices API ($0.183/hr) |
| DS11_v2 PAYG | ✅ 検証済 | Azure Retail Prices API ($0.229/hr) |
| Blob Storage Hot LRS | ✅ 検証済 | Azure Retail Prices API ($0.020/GB/月) |
| Key Vault Operations | ✅ 検証済 | Azure Retail Prices API ($0.03/10K ops) |
| Azure OpenAI GPT-4o | ⚠️ Web検索ベース | $0.0025/1K input, $0.010/1K output (API取得不可、Web情報) |
| 為替レート | ✅ 検証済 | exchangerate-api.com (158.62 JPY/USD) |

## 7. Notes

- 価格は 2026-04-19 時点の Azure Retail Prices API 取得値に基づく
- Spot VM 価格は変動するため、実際のコストは上下する可能性がある
- Azure for Research / Academic プログラムの割引が適用される場合、さらにコスト削減の余地がある
- 実験消耗品・分析費用・論文投稿費は概算値であり、実際の金額は研究の進行に応じて変動する
- MatterGen/MatterSim の Azure AI Foundry 経由での利用料金は、2026年4月時点ではプレビュー/無料利用枠の可能性あり（要確認）

---
> **⚠️ 免責事項**: 本文書は AI（SPReAD Builder）が生成した参考資料です。内容の正確性・完全性は保証されません。公的機関への提出前に、応募者ご自身の責任で内容を精査・修正してください。
