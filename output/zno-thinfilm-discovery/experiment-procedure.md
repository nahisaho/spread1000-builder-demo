# 実験手順書

## 概要

- **研究課題**: AI駆動型生成モデルによるレアメタルフリーZnO系薄膜新物質の探索と実験検証
- **研究期間**: 約180日間（交付決定日〜2027年1月6日）
- **研究者**: 1名
- **作成日**: 2026-04-19

```
Phase 1 (M1)    Phase 2 (M2-3)    Phase 3 (M3-4)    Phase 4 (M4-5)    Phase 5 (M5-6)
環境構築        AI候補探索         DFT精密計算        成膜実験          評価・論文
論文マイニング   MatterGen生成      電子構造評価       ベイズ最適化       特性測定
空白領域分析    MatterSim検証       実験計画策定       条件最適化        成果報告
```

---

## Phase 1: 環境構築・研究空白領域分析（1ヶ月目）

### 1.1 Azure 研究基盤の構築

**目標**: Azure ML ワークスペースと計算環境を構築し、研究パイプラインの基盤を整備する

#### 手順

1. **Bicep デプロイの実行**
   ```bash
   # phase5-deployment-checklist.md に従いデプロイ
   az deployment group create \
     --resource-group rg-znoresearch-prod \
     --template-file phase4-iac/main.bicep \
     --parameters phase4-iac/parameters/prod.bicepparam
   ```

2. **Python 環境の構築**（AML Compute Instance 上）
   ```bash
   conda create -n zno-research python=3.11 -y
   conda activate zno-research

   # MatterGen（結晶構造生成）
   pip install mattergen

   # MatterSim（ML力場）
   pip install mattersim

   # 解析ツール
   pip install pymatgen ase botorch ax-platform langchain openai
   pip install azureml-sdk mlflow
   ```

3. **Azure OpenAI 接続テスト**
   ```python
   from openai import AzureOpenAI

   client = AzureOpenAI(
       azure_endpoint="https://oai-znoresearch-prod.openai.azure.com/",
       api_version="2024-10-21",
       azure_ad_token_provider=get_token  # Managed Identity
   )
   response = client.chat.completions.create(
       model="gpt-4o",
       messages=[{"role": "user", "content": "ZnO thin film doping test"}]
   )
   print(response.choices[0].message.content)
   ```

4. **MLflow 実験追跡の初期化**
   ```python
   import mlflow
   mlflow.set_tracking_uri(ws.get_mlflow_tracking_uri())
   mlflow.set_experiment("zno-thinfilm-discovery")
   ```

**完了基準**: ◻️ GPU/CPU クラスタ動作確認 ◻️ MatterGen/MatterSim インストール成功 ◻️ OpenAI 接続成功

---

### 1.2 論文マイニングによる研究空白領域分析

**目標**: ZnO系ドーピング研究の論文コーパスから未探索の有望組成領域を体系的に抽出する

#### 手順

1. **論文データの収集**
   ```python
   # Scopus API でZnO薄膜ドーピング関連論文を取得
   import requests

   query = 'TITLE-ABS-KEY("ZnO" AND ("thin film" OR "sputtering") AND "dop*")'
   # 約3,000件の論文メタデータ + 抄録を取得
   # → Azure Blob Storage (research-data/papers/) に保存
   ```

2. **GPT-4o による論文解析パイプライン**

   各論文について以下を抽出:
   ```python
   EXTRACT_PROMPT = """
   以下の論文抄録から情報を抽出してJSON形式で返してください:
   - dopant_elements: ドーパント元素のリスト
   - substrate: 基板の種類
   - deposition_method: 成膜方法
   - target_property: 目標物性（導電性、透明性、光触媒活性等）
   - bandgap_eV: バンドギャップ値（報告がある場合）
   - performance_metric: 性能指標と値
   """
   ```

3. **研究空白領域の同定**
   ```python
   GAP_ANALYSIS_PROMPT = """
   ZnO系薄膜の{n}件の論文解析結果に基づき:
   1. 最も研究されているドーパント元素の上位10件
   2. 全く研究されていないレアメタルフリー元素の組合せ
   3. 2元素以上の共ドーピングで未探索の組合せ
   4. 探索済み組成空間のヒートマップ
   を分析し、有望な未探索領域を5つ提案してください。
   """
   ```

4. **結果の整理**
   - 未探索有望組成系リスト（Top 5〜10）を作成
   - 各組成系の有望性スコア（論文数の少なさ × 理論的期待度）を算出
   - MatterGen への入力条件として整理

**成果物**:
- `research-data/papers/`: 論文メタデータ（JSON）
- `research-data/gap-analysis/`: 研究空白領域分析レポート
- `research-data/gap-analysis/target-compositions.json`: MatterGen 入力用組成条件リスト

**完了基準**: ◻️ 論文3,000件以上解析完了 ◻️ 未探索有望組成系5件以上同定 ◻️ MatterGen入力条件策定

---

## Phase 2: AI候補物質生成・スクリーニング（2〜3ヶ月目）

### 2.1 MatterGen による候補構造生成

**目標**: レアメタルフリー制約下でZnO系新規結晶構造を約10,000件生成する

#### 手順

1. **元素制約の設定**
   ```python
   from mattergen.generate import generate_structures

   # レアメタルフリー制約: Zn, O + 豊富な元素のみ許可
   ALLOWED_ELEMENTS = [
       "Zn", "O",           # 基本構成
       "Al", "Si", "Ti",    # 豊富な金属
       "Mg", "Ca", "Sr",    # アルカリ土類
       "Fe", "Cu", "Mn",    # 3d遷移金属（豊富）
       "Sn", "Sb", "Bi",    # ポストT.M.
       "N", "F", "S",       # アニオン置換
   ]
   ```

2. **条件付き構造生成の実行**

   Phase 1 で同定した各有望組成系について:
   ```python
   for composition_constraint in target_compositions:
       with mlflow.start_run(run_name=f"mattergen-{composition_constraint['name']}"):
           structures = generate_structures(
               elements=composition_constraint["elements"],
               num_structures=2000,
               property_constraints={
                   "bandgap_eV": {"min": 2.0, "max": 4.0},
               },
               # チェックポイント: 500構造ごとに保存（Spot VM中断対策）
               checkpoint_every=500,
               checkpoint_dir="checkpoints/mattergen/",
           )
           # CIFファイルとして保存
           save_structures(structures, f"research-data/generated/{composition_constraint['name']}/")
           mlflow.log_metric("num_generated", len(structures))
   ```

3. **重複・異常構造の除去**
   ```python
   from pymatgen.analysis.structure_matcher import StructureMatcher

   matcher = StructureMatcher(ltol=0.2, stol=0.3, angle_tol=5)
   unique_structures = deduplicate(all_structures, matcher)
   # 原子間距離が不自然に近い構造（< 1.0 Å）も除去
   ```

**完了基準**: ◻️ 10,000構造以上生成 ◻️ 重複除去後のユニーク構造数記録 ◻️ MLflow に全メトリクス記録

---

### 2.2 MatterSim による安定性スクリーニング

**目標**: 生成構造の安定性を高速評価し、上位約50件に絞り込む

#### 手順

1. **MatterSim による一次スクリーニング**
   ```python
   from mattersim.predict import predict_stability

   results = []
   for struct in unique_structures:
       with mlflow.start_run(run_name=f"mattersim-{struct.id}", nested=True):
           prediction = predict_stability(
               structure=struct,
               properties=["energy", "forces", "stress", "phonon_stability"]
           )
           results.append({
               "id": struct.id,
               "formation_energy_eV": prediction.formation_energy,
               "e_above_hull_eV": prediction.energy_above_hull,
               "is_stable": prediction.energy_above_hull < 0.1,  # 100 meV/atom 閾値
               "phonon_stable": prediction.phonon_stable,
           })
   ```

2. **スクリーニング閾値**

   | フィルタ | 閾値 | 根拠 |
   |---------|------|------|
   | Formation energy | < 0 eV/atom | 熱力学的に安定 |
   | Energy above hull | < 0.1 eV/atom | 準安定構造を許容 |
   | Phonon stability | 虚数振動数なし | 動的安定性 |

3. **ランキングと絞り込み**
   ```python
   # 安定性スコアでランキング
   ranked = sorted(results, key=lambda x: x["e_above_hull_eV"])
   top_candidates = [r for r in ranked if r["is_stable"] and r["phonon_stable"]][:50]
   ```

4. **結果の可視化**
   ```python
   # pymatgen でConvex Hull プロット
   from pymatgen.analysis.phase_diagram import PhaseDiagram
   # 候補構造の安定性マップ（Energy above hull vs Formation energy）
   # → MLflow にアーティファクトとして保存
   ```

**成果物**:
- `research-data/screening/`: スクリーニング結果（CSV + JSON）
- `research-data/screening/top50-candidates.json`: 上位50候補の詳細データ
- MLflow: 全候補のメトリクス・ランキング・可視化

**完了基準**: ◻️ 全生成構造のスクリーニング完了 ◻️ 上位50候補の同定 ◻️ Convex Hull プロット作成

---

## Phase 3: DFT 精密計算・実験計画策定（3〜4ヶ月目）

### 3.1 DFT 精密計算

**目標**: 上位候補の電子構造・光学特性をDFTで精密に評価する

#### 手順

1. **VASP / Quantum ESPRESSO 入力ファイル生成**
   ```python
   from pymatgen.io.vasp import Poscar, Incar, Kpoints, Potcar

   for candidate in top_candidates:
       struct = candidate.structure
       # 構造最適化 → SCF → バンド構造 → DOS の4段階計算
       generate_vasp_inputs(
           structure=struct,
           output_dir=f"dft-calc/{candidate.id}/",
           calculations=["relax", "scf", "band", "dos"],
           functional="PBE+U",  # ZnO系に適したU補正
           u_values={"Zn": 8.5, "O": 0.0},  # 文献値ベース
       )
   ```

2. **計算の実行**（学外スパコン or Azure HPC）
   ```bash
   # VASP 計算ジョブ投入（各候補について）
   # 1候補あたり約100〜500 CPU時間
   # 合計: 50候補 × 300時間 = 15,000 CPU時間
   ```

3. **計算結果の評価**

   | 評価項目 | 計算方法 | 合格基準 |
   |---------|---------|---------|
   | バンドギャップ | PBE+U / HSE06 | 2.0〜4.0 eV |
   | 有効質量 | バンド曲率から算出 | 電子 < 1.0 m₀ |
   | 光学吸収端 | 誘電関数計算 | 可視光〜紫外 |
   | 安定性再確認 | DFT formation energy | MatterSim予測と±20%以内 |

4. **MatterSim予測との比較検証**
   ```python
   # MatterSim予測値とDFT計算値の相関分析
   correlation = compute_correlation(mattersim_predictions, dft_results)
   mlflow.log_metric("mattersim_dft_r2", correlation.r_squared)
   # → MatterSimの予測精度を定量的に評価（ノウハウとして記録）
   ```

**完了基準**: ◻️ 上位50候補のDFT計算完了 ◻️ バンド構造・DOS算出 ◻️ MatterSim精度検証

---

### 3.2 実験対象候補の選定と実験計画

**目標**: DFT結果に基づき、実験検証する候補を3〜5件に絞り込む

#### 選定基準

| 優先度 | 基準 | 重み |
|--------|------|------|
| 1 | バンドギャップが目標範囲（3.0〜3.5 eV）内 | 30% |
| 2 | Energy above hull が最小（安定性） | 25% |
| 3 | 構成元素が入手容易（ターゲット材料として調達可能） | 20% |
| 4 | 新規性（論文での報告なし） | 15% |
| 5 | スパッタリング成膜の実現可能性 | 10% |

#### 実験計画書の作成

各候補について以下を策定:
- ターゲット材料の組成・調達先
- 初期成膜条件の推定（DFT結果＋文献値ベース）
- ベイズ最適化のパラメータ空間定義
- 評価項目と測定手法のリスト

---

## Phase 4: スパッタリング成膜実験（4〜5ヶ月目）

### 4.1 ターゲット材料の準備

**目標**: 選定した候補組成のスパッタリングターゲットを準備する

| 項目 | 詳細 |
|------|------|
| 成膜方法 | RFマグネトロンスパッタリング |
| ターゲット | ZnO系複合ターゲット（候補組成に応じて調達 or 作製） |
| 基板 | ガラス基板（Corning Eagle XG）、Si(100) |
| ガス | Ar（スパッタガス）、O₂（反応性ガス） |

### 4.2 ベイズ最適化による成膜条件探索

**目標**: 最小限の実験回数で最適な成膜条件を見つける

#### パラメータ空間

| パラメータ | 範囲 | 単位 |
|-----------|------|------|
| 基板温度 | RT〜400 | ℃ |
| 成膜圧力 | 0.3〜2.0 | Pa |
| RF電力 | 50〜200 | W |
| O₂/Ar流量比 | 0〜30 | % |
| 成膜時間 | 30〜120 | min |

#### ベイズ最適化の実装

```python
from botorch.models import SingleTaskGP
from botorch.acquisition import ExpectedImprovement
from ax import optimize

# 最適化目標: 結晶性（XRDピーク強度）の最大化
best_parameters, values, experiment, model = optimize(
    parameters=[
        {"name": "substrate_temp", "type": "range", "bounds": [25.0, 400.0]},
        {"name": "pressure_pa", "type": "range", "bounds": [0.3, 2.0]},
        {"name": "rf_power_w", "type": "range", "bounds": [50.0, 200.0]},
        {"name": "o2_ar_ratio", "type": "range", "bounds": [0.0, 30.0]},
        {"name": "deposition_min", "type": "range", "bounds": [30.0, 120.0]},
    ],
    evaluation_function=evaluate_film,  # 実験実施 → 測定 → スコア返却
    objective_name="crystallinity_score",
    total_trials=30,  # 最大30回の実験
)
```

#### 実験ワークフロー（1サンプルあたり）

```
成膜条件設定 → スパッタリング実行 → 膜厚測定 → XRD測定
   (10 min)      (30-120 min)        (10 min)    (30 min)
                                         ↓
                                    BoTorch に結果入力
                                         ↓
                                    次の条件を提案
```

### 4.3 実験記録

各実験について以下を記録（Azure Blob Storage に保存）:

| 記録項目 | 形式 | 保存先 |
|---------|------|--------|
| 成膜条件パラメータ | JSON | `research-data/experiments/conditions/` |
| XRD 生データ | CSV/XY | `research-data/experiments/xrd/` |
| 膜厚データ | CSV | `research-data/experiments/thickness/` |
| 成膜ログ（装置出力） | TXT | `research-data/experiments/logs/` |
| サンプル写真 | JPEG | `research-data/experiments/photos/` |

**完了基準**: ◻️ 候補3件以上で成膜実施 ◻️ 少なくとも1件で結晶性確認（XRD） ◻️ BoTorch最適化ログ記録

---

## Phase 5: 膜特性評価・論文執筆（5〜6ヶ月目）

### 5.1 膜特性の総合評価

**目標**: 合成した薄膜の結晶構造・光学特性・電気特性を系統的に評価する

#### 測定項目と手法

| 測定項目 | 手法 | 装置 | 評価基準 |
|---------|------|------|---------|
| 結晶構造 | XRD（θ-2θ） | 自機関 | ZnO(002)ピーク一致度 |
| 結晶粒径 | Scherrer式 | XRDデータから算出 | > 10 nm |
| 表面形態 | SEM | 外部委託 | 表面粗さ、膜均一性 |
| 組成分析 | EDS / XRF | 外部委託 | 目標組成との一致度 |
| 膜厚 | 触針式プロファイラ | 自機関 | 100〜500 nm |
| 光学特性 | UV-Vis 分光 | 自機関 | 透過率、バンドギャップ |
| 電気特性 | ホール効果測定 | 自機関 or 外部 | 抵抗率、キャリア濃度、移動度 |

#### AI予測と実験値の比較

```python
comparison_table = {
    "property": ["bandgap_eV", "lattice_a", "lattice_c", "formation_energy"],
    "MatterSim_prediction": [...],
    "DFT_calculation": [...],
    "experimental_value": [...],
    "error_mattersim_pct": [...],
    "error_dft_pct": [...],
}
# → AI予測精度の定量的評価（ノウハウとして記録）
mlflow.log_dict(comparison_table, "ai-vs-experiment-comparison.json")
```

### 5.2 ノウハウの体系的記録

Phase 1〜5 を通じて得られた知見を体系的に記録:

| ノウハウカテゴリ | 記録内容 | 保存先 |
|----------------|---------|--------|
| MatterGen条件設定 | 元素制約・物性条件の最適パラメータ | `knowhow/mattergen-settings.md` |
| MatterSimスクリーニング閾値 | 各閾値の適切性と調整履歴 | `knowhow/mattersim-thresholds.md` |
| LLM論文マイニング | 効果的なプロンプト設計パターン | `knowhow/llm-prompts.md` |
| BoTorch最適化 | 獲得関数選択・パラメータ空間設計 | `knowhow/bayesian-optimization.md` |
| 失敗事例と教訓 | 失敗した条件設定と原因分析 | `knowhow/lessons-learned.md` |

### 5.3 論文執筆

#### 論文構成案

| セクション | 内容 |
|-----------|------|
| Title | AI-Driven Discovery of Rare-Metal-Free ZnO-Based Thin Film Materials Using Generative Models |
| Abstract | MatterGen+MatterSimパイプラインによるZnO系新物質発見の要約 |
| Introduction | ZnOドーピング研究の現状と課題、MatterGen/MatterSimの革新性 |
| Methods | AI探索パイプライン（LLM→MatterGen→MatterSim→DFT→実験）の詳細 |
| Results | 生成→スクリーニング→DFT→実験の各段階の結果 |
| Discussion | AI予測 vs 実験値の比較、方法論の有効性と限界 |
| Conclusion | 新物質発見の成果、AI for Materials への示唆 |

#### 投稿先候補

| ジャーナル | IF | 分野適合性 | 備考 |
|-----------|-----|----------|------|
| ACS Applied Materials & Interfaces | ~9.5 | ◎ | 材料応用 |
| Journal of Materials Chemistry A | ~11.0 | ◎ | 材料化学 |
| npj Computational Materials | ~9.5 | ◎ | 計算材料科学 |
| Chemistry of Materials | ~7.2 | ○ | 材料化学 |

### 5.4 データ公開・成果報告

| 成果物 | 公開先 | ライセンス |
|-------|--------|----------|
| MatterGen生成構造データ（CIF） | Zenodo | CC-BY 4.0 |
| DFT計算結果 | Zenodo | CC-BY 4.0 |
| AI材料探索パイプライン（コード） | GitHub | MIT |
| ワークフローテンプレート | GitHub | MIT |
| 実験データ（XRD, SEM, 光学/電気） | Zenodo | CC-BY 4.0 |

---

## 安全管理

### 実験室での安全対策

| リスク | 対策 |
|-------|------|
| スパッタリング装置の高電圧 | 接地確認、安全インターロック |
| ターゲット材料の粉末取扱い | 防塵マスク、手袋、ドラフトチャンバー内で作業 |
| Ar/O₂ ガスボンベ | ボンベ固定、定期リーク検査 |
| 化学薬品（基板洗浄用） | MSDS確認、適切な廃液処理 |

### データバックアップ

| データ種別 | バックアップ先 | 頻度 |
|-----------|-------------|------|
| 計算データ（CIF, DFT） | Azure Blob Storage (LRS) | 自動（即時） |
| 実験データ | Azure Blob Storage + 外部HDD | 毎日 |
| 論文原稿 | GitHub Private Repo | 毎コミット |
| ノウハウ記録 | Azure Blob Storage | 毎週 |

---

## マイルストーン・判定基準

| 時期 | マイルストーン | Go/No-Go判定基準 |
|------|-------------|-----------------|
| 1ヶ月後 | 環境構築完了 + 研究空白領域リスト | 有望組成系5件以上 → Go |
| 3ヶ月後（中間） | MatterGen候補生成 + MatterSimスクリーニング完了 | DFT候補3件以上 → Go |
| 4ヶ月後 | DFT精密計算完了 + 実験候補選定 | 実験対象1件以上確定 → Go |
| 5ヶ月後 | 成膜実験完了 | 結晶性確認1件以上 → Go |
| 6ヶ月後（最終） | 特性評価完了 + 論文投稿 | 論文投稿完了 |

### 各Go/No-Go での代替計画

| 判定 | 代替計画 |
|------|---------|
| Phase 2 で有望候補が不足 | 元素制約の緩和、物性条件の変更、生成数増加 |
| Phase 3 で DFT と MatterSim の乖離が大きい | MatterSim 閾値の再調整、DFT候補数の拡大 |
| Phase 4 で結晶性が得られない | 成膜条件の探索範囲拡大、ポストアニール処理の追加 |
| Phase 5 で論文投稿に至らない | プレプリント（arXiv）投稿 + ワークフロー公開に注力 |

---

> **⚠️ 免責事項**: 本文書は AI（SPReAD Builder）が生成した参考資料です。内容の正確性・完全性は保証されません。公的機関への提出前に、応募者ご自身の責任で内容を精査・修正してください。
