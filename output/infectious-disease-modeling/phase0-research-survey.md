# Web 調査結果サマリー: AI × 感染症数理モデルシミュレーション

**調査日**: 2026-04-19
**プロジェクト**: infectious-disease-modeling

## 1. 先行研究・関連事例

### 事例 1: AI for Modelling Infectious Disease Epidemics (Kraemer et al., Nature, 2025)

- **出典**: Kraemer MUG et al. "Artificial Intelligence for Modelling Infectious Disease Epidemics." Nature 638, 623–635 (2025). DOI: 10.1038/s41586-024-08564-w
- **概要**: 感染症疫学におけるAI活用の包括的レビュー。時系列基盤モデル（Foundation Models）、グラフニューラルネットワーク（GNN）、変分ベイズ推論、強化学習を用いた感染症モデリングの最新動向を整理。
- **主要知見**:
  - 時系列基盤モデルがゼロショットで感染症予測・ナウキャスティングに適用可能
  - GNNが地域間の時空間的感染動態をモデル化し、COVID-19症例予測やILI予測に成功
  - 深層生成モデルによるサロゲートモデルが推論を加速（数週間→数時間）
  - 強化学習（RL）が介入戦略の最適化に有望
- **関連性**: 本研究の中核手法（GNN + 数理モデル + RL）の理論的基盤

### 事例 2: Hybrid Epidemiological Model (Chibawe & Nyirenda, 2025)

- **出典**: Chibawe G, Nyirenda M. "A Hybrid Epidemiological Model Approach to Improvement of Predictive Accuracy in Zambian Infectious Diseases Modelling." Zambia ICT Journal (2025).
- **概要**: ザンビアのCOVID-19データ（2020–2024）を用いて、SEIRモデルとMLを統合したハイブリッドモデルを構築。環境要因や政策介入を統合し、純粋なODEモデルより予測精度を改善。
- **関連性**: 本研究で採用するSEIR + AI統合アプローチの実践例

### 事例 3: Transfer GNN for Pandemic Forecasting (Panagopoulos et al., AAAI, 2021)

- **出典**: Panagopoulos G, Nikolentzos G, Vazirgiannis M. "Transfer Graph Neural Networks for Pandemic Forecasting." AAAI 35, 4838–4845 (2021).
- **概要**: GNNと転移学習を用いて感染症の拡散を予測。人口移動と疾患拡散パターンをモデル化し、複数地域での予測精度を向上。
- **関連性**: 複数国データの横断的分析にGNNを適用する本研究の方法論の基盤

### 事例 4: CausalGNN for Spatio-Temporal Forecasting (Wang et al., AAAI, 2022)

- **出典**: Wang L. et al. "CausalGNN: Causal-Based Graph Neural Networks for Spatio-Temporal Epidemic Forecasting." AAAI 36, 12191–12199 (2022).
- **概要**: 因果推論を統合したGNNで時空間的な感染症予測を実施。従来のGNNを超える予測精度を達成。
- **関連性**: 介入戦略の因果的効果評価に直結する手法

### 事例 5: Reinforcement Learning for Epidemic Control (Mehrjou et al., PLoS Comput. Biol., 2023)

- **出典**: Mehrjou A. et al. "Pyfectious: An individual-level simulator to discover optimal containment policies for epidemic diseases." PLoS Comput. Biol. 19, e1010799 (2023).
- **概要**: 個人レベルシミュレータと強化学習を組み合わせて、最適な封じ込め政策を発見。ワクチン接種戦略や行動制限の効果を定量的に評価。
- **関連性**: 本研究の介入戦略評価に直接適用可能な手法

### 事例 6: Cola-GNN for ILI Prediction (Deng et al., ACM CIKM, 2020)

- **出典**: Deng S. et al. "Cola-GNN: Cross-location Attention based Graph Neural Networks for Long-term ILI Prediction." ACM CIKM (2020).
- **概要**: クロスロケーション注意機構を持つGNNでインフルエンザ様疾患（ILI）の長期予測を実施。
- **関連性**: 複数国・複数疾患の時空間パターン学習の具体的手法

## 2. 利用可能なデータセット

| データソース | 内容 | アクセス |
|---|---|---|
| WHO Global Health Observatory (GHO) | 各国の感染症サーベイランスデータ | 公開API |
| Our World in Data (OWID) | COVID-19日次データ（症例・死亡・ワクチン接種・超過死亡） | GitHub公開 |
| WHO COVID-19 Situation Dashboard | COVID-19リアルタイムデータ | 公開 |
| UNOCHA Humanitarian Data Exchange | COVID-19症例データ（CSV形式） | 公開 |
| CDC FluView | 米国インフルエンザサーベイランスデータ | 公開API |
| HealthMap / ProMED | デング熱等の感染症アウトブレイクデータ | 公開 |
| GISAID | 病原体ゲノム配列データ | 登録制 |

## 3. 適用可能な AI/ML 手法

| 手法 | 適用場面 | 成熟度 |
|---|---|---|
| 時系列基盤モデル（TimeGPT等） | 感染症予測・ナウキャスティング | 実用段階 |
| グラフニューラルネットワーク（GNN） | 地域間感染動態モデリング | 初期研究成果 |
| Physics-Informed Neural Networks (PINN) | SIR/SEIR ODE制約付き学習 | 研究段階 |
| 変分ベイズ推論 | パラメータ推定の高速化 | ソフトウェア利用可能 |
| 強化学習（RL） | 介入戦略の最適化 | 概念実証段階 |
| アンサンブル手法 | 複数モデルの統合予測 | 標準的実践 |
| Neural ODE | 連続時間動態のニューラルネットワーク表現 | 研究段階 |
| 因果推論 + ML | 介入効果の定量的評価 | 初期研究 |

## 4. 最新の政策動向

- 文部科学省「AI for Science 萌芽的挑戦研究創出事業（SPReAD）」にて、AI × 感染症疫学は公衆衛生分野における萌芽的テーマとして位置づけ可能
- WHO がデジタルヘルスとイノベーションの推進計画を策定（2024年以降）
- Lancet Infectious Diseases (2026) にて、AI × 感染症の包括的フレームワークが提唱

---
> **⚠️ 免責事項**: 本文書は AI（SPReAD Builder）が生成した参考資料です。内容の正確性・完全性は保証されません。公的機関への提出前に、応募者ご自身の責任で内容を精査・修正してください。
