# Phase 0 — Web リサーチサマリー

## 1. MatterGen（Microsoft Research, Nature 2025）

- **概要**: 拡散モデルベースの新規無機結晶構造生成AI。化学組成・対称性・物性条件をプロンプトとして、新規安定結晶構造を直接生成
- **性能**: 従来AIモデルと比較し、新規かつ安定な構造を生成する確率が2倍。エネルギー極小値に15倍近い構造を出力
- **実績**: TaCr₂O₆等の生成構造が実験室で合成・検証済み
- **学習データ**: Materials Project / Alexandria の60万超の安定結晶構造
- **利用環境**: GitHub（microsoft/mattergen）でOSS公開、Azure AI Foundry Labs でも利用可
- **GPU要件**: 推論には CUDA 対応 GPU（VRAM 8GB以上推奨）。PyTorch + PyTorch Geometric ベース

**参考文献**:
- Zeni et al., "MatterGen: a generative model for inorganic materials design", Nature (2025)
- GitHub: https://github.com/microsoft/mattergen

## 2. MatterSim（Microsoft Research, 2024）

- **概要**: 全元素対応のユニバーサル機械学習力場。DFT計算のエミュレータとして機能
- **性能**: 0–5000 K、最大1000 GPa の広範な温度・圧力条件に対応。有限温度・圧力特性予測精度が従来最良MLポテンシャルの10倍
- **特徴**: E(3)等変メッセージパッシングNN。ファインチューニングにより学習データ要件を97%削減可能
- **モデル**: MatterSim-v1.0.0-1M / 5M が利用可能
- **利用環境**: GitHub（microsoft/mattersim）、Azure AI Model Catalog

**参考文献**:
- Yang et al., "MatterSim: A Deep Learning Atomistic Model Across Elements, Temperatures and Pressures", arXiv:2405.04967 (2024)
- GitHub: https://github.com/microsoft/mattersim

## 3. ZnO薄膜のAI/ML活用研究動向（2024–2025）

- **レアメタルフリードーパント**: アルカリ土類金属（Ca, Mg）、遷移金属（Co, Ni, Fe, Cu, Zr）が有望
- **ML活用**: バンドギャップ・電気特性・合成-構造-物性関係の予測にMLを適用する研究が増加
- **DFT+U＋ML統合**: 適切なドーパントと濃度の高スループット予測フレームワーク
- **課題**: 薄膜特有の界面効果・成膜条件依存性のモデリングはまだ発展途上

**参考文献**:
- Springer: "Sol–gel derived ZnO nanoparticles doped with transition metals" (2025)
- RSC: "Integrating density functional theory with machine learning for ZnO" (2025)

## 4. SPReAD（AI for Science 萌芽的挑戦研究創出事業）第1回公募情報

- **公募期間**: 令和8年4月17日（金）～5月18日（月）正午
- **研究期間**: 交付決定日～2027年1月6日（約180日間）
- **支援額**: 直接経費500万円以下（間接経費+30%、最大650万円）
- **採択見込み**: 第1回・第2回合計 約1,000件
- **対象**: 個人研究（グループ不可）、全分野対象
- **人件費**: 対象外

## 5. Azure GPU VM — 計算リソース候補

| VM シリーズ | GPU | VRAM | 用途 |
|-----------|-----|------|------|
| NC6s_v3 | V100 x1 | 16 GB | MatterGen推論、軽量学習 |
| NC24s_v3 | V100 x4 | 64 GB | 中規模学習 |
| NC24ads_A100_v4 | A100 x1 | 80 GB | MatterGen/MatterSimファインチューニング |
| NCasT4_v3 | T4 x1 | 16 GB | コスト効率の高い推論 |

---
> **⚠️ 免責事項**: 本文書は AI（SPReAD Builder）が生成した参考資料です。内容の正確性・完全性は保証されません。公的機関への提出前に、応募者ご自身の責任で内容を精査・修正してください。
