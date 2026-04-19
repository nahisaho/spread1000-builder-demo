# 実験手順書

## 概要

- **研究課題**: AI統合型感染症数理モデルによる流行動態シミュレーションと介入戦略の定量的評価
- **研究期間**: 約180日間（交付決定日〜研究期間終了日）
- **研究者**: 1名
- **作成日**: 2026-04-19

```
Phase 1 (M1-2)      Phase 2 (M3-4)         Phase 3 (M5-6)
環境構築             SEIR+AI統合モデル        シミュレーション
データ収集           PINN/Neural ODE         強化学習
前処理・EDA          GNNモデル構築           因果推論・XAI
グラフ構造設計        ハイパラ最適化          論文執筆
```

---

## Phase 1: 環境構築・データ収集・前処理（Month 1–2）

### 1.1 Azure 研究基盤の構築

**目標**: Azure ML ワークスペースと計算環境を構築し、実験パイプラインの基盤を整備する

#### 手順

1. **Bicep デプロイの実行**
   ```bash
   # phase5-deployment-checklist.md に従いデプロイ
   az deployment group create \
     --resource-group rg-idmodeling-prod \
     --template-file phase4-iac/main.bicep \
     --parameters phase4-iac/parameters/prod.bicepparam
   ```

2. **Azure ML Workspace 接続確認**

   | 項目 | 値 |
   |------|-----|
   | Workspace 名 | mlw-idmodeling-prod |
   | リソースグループ | rg-idmodeling-prod |
   | リージョン | East US |
   | 接続状態 | ☐ 確認済み |

   ```bash
   az ml workspace show \
     --name mlw-idmodeling-prod \
     --resource-group rg-idmodeling-prod
   ```

3. **Compute Target 確認**

   | リソース | SKU | ノード数 | スケール設定 | Priority |
   |----------|-----|---------|-------------|----------|
   | cc-gpu-a100 | Standard_NC24ads_A100_v4 | min: 0 / max: 2 | idle: 5min | LowPriority |
   | ci-dev | Standard_D4as_v5 | 1 | idle shutdown: 30min | Dedicated |

   ```bash
   az ml compute show --name cc-gpu-a100 \
     --workspace-name mlw-idmodeling-prod \
     -g rg-idmodeling-prod
   ```

4. **Python 環境の構築**（AML Compute Instance 上）
   ```bash
   conda create -n idmodeling python=3.11 -y
   conda activate idmodeling

   # 数理モデリング・AI コア
   pip install torch torchvision torchaudio --index-url https://download.pytorch.org/whl/cu121
   pip install torch-geometric
   pip install torchdiffeq          # Neural ODE ソルバー
   pip install dgl -f https://data.dgl.ai/wheels/torch-2.1/cu121/repo.html

   # ベイズ推論
   pip install numpyro jax jaxlib
   pip install cmdstanpy && install_cmdstan

   # 強化学習
   pip install stable-baselines3 gymnasium

   # 因果推論・XAI
   pip install dowhy econml
   pip install shap captum

   # データ処理・可視化
   pip install pandas numpy scipy matplotlib seaborn plotly
   pip install geopandas folium    # 地理空間可視化

   # Azure ML / MLflow
   pip install azure-ai-ml mlflow azureml-mlflow
   pip install azure-identity openai
   ```

5. **Azure ML 環境定義の登録**
   ```yaml
   # environment.yml
   $schema: https://azuremlschemas.azureedge.net/latest/environment.schema.json
   name: idmodeling-env
   build:
     path: ./docker
     dockerfile_path: Dockerfile
   description: "Infectious disease modeling environment with PyTorch, GNN, Neural ODE, RL"
   ```

   ```dockerfile
   # docker/Dockerfile
   FROM mcr.microsoft.com/azureml/curated/acpt-pytorch-2.1-cuda12.1:latest
   RUN pip install torch-geometric torchdiffeq dgl \
       numpyro stable-baselines3 gymnasium \
       dowhy econml shap captum \
       geopandas folium
   ```

   ```bash
   az ml environment create --file environment.yml \
     -g rg-idmodeling-prod -w mlw-idmodeling-prod
   ```

6. **Azure OpenAI 接続テスト**
   ```python
   from openai import AzureOpenAI
   from azure.identity import DefaultAzureCredential

   credential = DefaultAzureCredential()
   token = credential.get_token("https://cognitiveservices.azure.com/.default")

   client = AzureOpenAI(
       azure_endpoint="https://oai-idmodeling-prod.openai.azure.com/",
       api_version="2024-10-21",
       azure_ad_token=token.token
   )
   response = client.chat.completions.create(
       model="gpt-4o",
       messages=[{"role": "user", "content": "SEIR model parameter estimation test"}]
   )
   print(response.choices[0].message.content)
   ```

7. **MLflow 実験追跡の初期化**
   ```python
   import mlflow
   from azure.ai.ml import MLClient
   from azure.identity import DefaultAzureCredential

   ml_client = MLClient(
       DefaultAzureCredential(),
       subscription_id="<SUBSCRIPTION_ID>",
       resource_group_name="rg-idmodeling-prod",
       workspace_name="mlw-idmodeling-prod"
   )
   mlflow.set_tracking_uri(ml_client.workspaces.get("mlw-idmodeling-prod").mlflow_tracking_uri)
   mlflow.set_experiment("infectious-disease-modeling")
   ```

**完了基準**: ☐ GPU Cluster 動作確認 ☐ 全ライブラリのインストール成功 ☐ OpenAI 接続成功 ☐ MLflow 初期化完了

---

### 1.2 データ収集

**目標**: 複数国の感染症サーベイランスデータと政策介入データを収集する

#### データソースと取得手順

| # | データ名 | ソース | 形式 | 取得方法 |
|---|---------|--------|------|---------|
| 1 | COVID-19 日次データ | Our World in Data (OWID) | CSV | GitHub API |
| 2 | インフルエンザ ILI データ | WHO GHO | JSON | REST API |
| 3 | インフルエンザ（米国） | CDC FluView | CSV/JSON | 公開 API |
| 4 | デング熱症例データ | WHO GHO | JSON | REST API |
| 5 | 政策介入インデックス | Oxford COVID-19 GRT | CSV | GitHub |
| 6 | 人口移動データ | Google COVID-19 Open Data | CSV | BigQuery |

#### 取得スクリプト

```python
# scripts/data_collection.py
import pandas as pd
import requests
from pathlib import Path

DATA_DIR = Path("data/raw")
DATA_DIR.mkdir(parents=True, exist_ok=True)

# 1. OWID COVID-19 データ
def fetch_owid_covid():
    url = "https://raw.githubusercontent.com/owid/covid-19-data/master/public/data/owid-covid-data.csv"
    df = pd.read_csv(url)
    df.to_parquet(DATA_DIR / "owid_covid.parquet", index=False)
    print(f"OWID COVID-19: {len(df)} rows, {df['location'].nunique()} countries")
    return df

# 2. WHO GHO インフルエンザデータ
def fetch_who_influenza():
    url = "https://ghoapi.azureedge.net/api/Indicator"
    # ILI (Influenza-Like Illness) indicators
    indicators = ["WHS3_49", "WHS3_50"]
    dfs = []
    for ind in indicators:
        resp = requests.get(f"https://ghoapi.azureedge.net/api/{ind}")
        if resp.status_code == 200:
            dfs.append(pd.DataFrame(resp.json()["value"]))
    df = pd.concat(dfs, ignore_index=True)
    df.to_parquet(DATA_DIR / "who_influenza.parquet", index=False)
    print(f"WHO Influenza: {len(df)} rows")
    return df

# 3. CDC FluView データ
def fetch_cdc_fluview():
    url = "https://gis.cdc.gov/grasp/flu2/PostPhase02DataDownload"
    # CDC ILINet national data
    resp = requests.get(
        "https://gis.cdc.gov/grasp/flu2/GetPhase02InitApp?appVersion=Public"
    )
    # Fallback: use pre-processed CSV from CDC website
    df = pd.read_csv(
        "https://gis.cdc.gov/grasp/flu2/GetData/ILINet_National.csv",
        skiprows=1
    )
    df.to_parquet(DATA_DIR / "cdc_fluview.parquet", index=False)
    print(f"CDC FluView: {len(df)} rows")
    return df

# 4. Oxford COVID-19 Government Response Tracker
def fetch_oxcgrt():
    url = "https://raw.githubusercontent.com/OxCGRT/covid-policy-tracker/master/data/OxCGRT_nat_latest.csv"
    df = pd.read_csv(url)
    df.to_parquet(DATA_DIR / "oxcgrt.parquet", index=False)
    print(f"OxCGRT: {len(df)} rows, {df['CountryName'].nunique()} countries")
    return df

if __name__ == "__main__":
    fetch_owid_covid()
    fetch_who_influenza()
    fetch_cdc_fluview()
    fetch_oxcgrt()
    print("Data collection complete.")
```

#### Blob Storage へのアップロード

```bash
az storage blob upload-batch \
  --account-name stidmodelingprod \
  --destination raw \
  --source ./data/raw/ \
  --auth-mode login
```

#### Azure ML Data Asset 登録

```yaml
# data-asset-raw.yml
$schema: https://azuremlschemas.azureedge.net/latest/data.schema.json
name: infectious-disease-raw
version: "1"
type: uri_folder
path: azureml://datastores/workspaceblobstore/paths/raw/
description: "Raw surveillance data (OWID, WHO, CDC, OxCGRT)"
```

```bash
az ml data create --file data-asset-raw.yml \
  -g rg-idmodeling-prod -w mlw-idmodeling-prod
```

**完了基準**: ☐ 全データソースの取得成功 ☐ Blob Storage にアップロード完了 ☐ Data Asset v1 登録完了

---

### 1.3 データ前処理

**目標**: 生データをクリーニングし、モデル学習に使用可能な特徴量データセットを作成する

#### 前処理パイプライン

| ステップ | 処理内容 | 入力 | 出力 |
|---------|---------|------|------|
| 1 | 国コード統一・時間軸整合 | raw/*.parquet | cleaned/ |
| 2 | 欠損データ補完（線形補間 + LLM支援） | cleaned/ | imputed/ |
| 3 | 特徴量エンジニアリング（Rt推定、移動平均） | imputed/ | features/ |
| 4 | グラフ構造設計（国ノード、移動エッジ） | features/ + mobility | graph/ |
| 5 | Train/Val/Test 分割 | features/ | splits/ |

#### 前処理スクリプト

```python
# scripts/preprocess.py
import pandas as pd
import numpy as np
from pathlib import Path

def standardize_country_codes(df: pd.DataFrame) -> pd.DataFrame:
    """ISO 3166-1 alpha-3 コードに統一"""
    # OWID uses iso_code, OxCGRT uses CountryCode
    # 統一マッピングテーブルを適用
    pass

def compute_reproduction_number(cases: pd.Series, serial_interval: float = 5.0) -> pd.Series:
    """実効再生産数 Rt の推定（Cori et al. method）"""
    # 7日間移動平均ベースの簡易Rt
    smoothed = cases.rolling(7, center=True).mean()
    rt = smoothed / smoothed.shift(int(serial_interval))
    return rt.clip(0, 10)

def build_graph_structure(mobility_data: pd.DataFrame, threshold: float = 0.01):
    """国間の人口移動データからグラフ構造を構築"""
    # ノード: 国（200+）
    # エッジ: 人口移動量が閾値以上の国ペア
    # エッジ重み: 正規化された移動量
    pass

def split_temporal(df: pd.DataFrame, train_ratio=0.7, val_ratio=0.15):
    """時系列データの時間ベース分割"""
    n = len(df)
    train_end = int(n * train_ratio)
    val_end = int(n * (train_ratio + val_ratio))
    return df[:train_end], df[train_end:val_end], df[val_end:]
```

- 分割比率: Train 70% / Val 15% / Test 15%（時系列分割）

#### LLM 支援によるデータ品質チェック

```python
# GPT-4o を使用した非構造レポートの構造化
def extract_structured_data(report_text: str) -> dict:
    """サーベイランスレポートから構造化データを抽出"""
    response = client.chat.completions.create(
        model="gpt-4o",
        messages=[
            {"role": "system", "content": "You are a data extraction assistant for epidemiological surveillance reports."},
            {"role": "user", "content": f"Extract case counts, dates, and locations from this report:\n{report_text}"}
        ],
        response_format={"type": "json_object"}
    )
    return json.loads(response.choices[0].message.content)
```

**完了基準**: ☐ 欠損率 < 5% ☐ 国コード統一完了 ☐ Rt 推定値の妥当性確認 ☐ グラフ構造定義完了 ☐ データ分割完了

---

### 1.4 探索的データ分析（EDA）

**目標**: データの分布・トレンド・国間相関を把握し、モデル設計にフィードバックする

```python
# scripts/eda.py
import matplotlib.pyplot as plt
import seaborn as sns
import geopandas as gpd

# 1. 時系列トレンドの可視化（主要10カ国）
# 2. Rt の時空間ヒートマップ
# 3. 国間相関行列（感染動態の類似度）
# 4. 政策介入タイミングと感染曲線の関係
# 5. 地理空間的な感染拡大パターン（Choropleth map）
```

**完了基準**: ☐ EDA レポート完成 ☐ グラフ定義確定 ☐ Phase 2 への引き継ぎ事項整理

---

## Phase 2: 数理モデル構築・AI統合（Month 3–4）

### 2.1 ベースライン SEIR モデル

**目標**: 各疾患・各国について従来型 SEIR モデルをフィッティングし、ベンチマークを確立する

#### モデル定義

```python
# models/seir_baseline.py
import numpy as np
from scipy.integrate import solve_ivp
from scipy.optimize import minimize

class SEIRModel:
    """Classic SEIR compartmental model"""

    def __init__(self, N: float, beta: float, sigma: float, gamma: float):
        self.N = N          # 総人口
        self.beta = beta    # 感染率
        self.sigma = sigma  # 潜伏期間の逆数 (1/incubation)
        self.gamma = gamma  # 回復率 (1/infectious period)

    def deriv(self, t, y):
        S, E, I, R = y
        dSdt = -self.beta * S * I / self.N
        dEdt = self.beta * S * I / self.N - self.sigma * E
        dIdt = self.sigma * E - self.gamma * I
        dRdt = self.gamma * I
        return [dSdt, dEdt, dIdt, dRdt]

    def solve(self, y0, t_span, t_eval):
        return solve_ivp(self.deriv, t_span, y0, t_eval=t_eval, method='RK45')

    def fit(self, observed_cases, population, t_eval):
        """最小二乗法によるパラメータ推定"""
        def loss(params):
            beta, sigma, gamma = params
            self.beta, self.sigma, self.gamma = beta, sigma, gamma
            y0 = [population - 1, 0, 1, 0]
            sol = self.solve(y0, (0, len(t_eval)), t_eval)
            predicted = sol.y[2]  # I compartment
            return np.sum((predicted - observed_cases) ** 2)

        result = minimize(loss, x0=[0.3, 0.2, 0.1], bounds=[(0.01, 1)] * 3)
        return result
```

#### ジョブ定義

```yaml
# jobs/seir-baseline.yml
$schema: https://azuremlschemas.azureedge.net/latest/commandJob.schema.json
experiment_name: infectious-disease-modeling
display_name: seir-baseline-fitting
command: >
  python models/seir_baseline.py
  --data_path ${{inputs.data}}
  --diseases covid19 influenza dengue
  --countries top20
  --output_dir ${{outputs.model}}
environment: azureml:idmodeling-env@latest
compute: azureml:ci-dev
inputs:
  data:
    type: uri_folder
    path: azureml:infectious-disease-raw@latest
outputs:
  model:
    type: uri_folder
```

```bash
az ml job create --file jobs/seir-baseline.yml \
  -g rg-idmodeling-prod -w mlw-idmodeling-prod
```

**完了基準**: ☐ 3疾患 × 20国のSEIRフィッティング完了 ☐ ベースラインRMSE/MAE記録 ☐ MLflow にメトリクス登録

---

### 2.2 PINN / Neural ODE による SEIR 統合モデル

**目標**: SEIR 微分方程式の制約を NN に埋め込み、パラメータ推定を10–100倍高速化する

#### モデル定義

```python
# models/pinn_seir.py
import torch
import torch.nn as nn
from torchdiffeq import odeint

class NeuralSEIR(nn.Module):
    """Neural ODE with SEIR physics constraints"""

    def __init__(self, hidden_dim=64):
        super().__init__()
        # パラメータを学習する NN
        self.param_net = nn.Sequential(
            nn.Linear(4, hidden_dim),
            nn.Tanh(),
            nn.Linear(hidden_dim, hidden_dim),
            nn.Tanh(),
            nn.Linear(hidden_dim, 3),  # beta, sigma, gamma
            nn.Softplus()  # パラメータは正値
        )

    def forward(self, t, y):
        S, E, I, R = y[..., 0], y[..., 1], y[..., 2], y[..., 3]
        N = S + E + I + R
        params = self.param_net(y)
        beta, sigma, gamma = params[..., 0], params[..., 1], params[..., 2]

        dSdt = -beta * S * I / N
        dEdt = beta * S * I / N - sigma * E
        dIdt = sigma * E - gamma * I
        dRdt = gamma * I
        return torch.stack([dSdt, dEdt, dIdt, dRdt], dim=-1)

class PINNTrainer:
    """PINN trainer with physics-informed loss"""

    def __init__(self, model, lr=1e-3):
        self.model = model
        self.optimizer = torch.optim.Adam(model.parameters(), lr=lr)

    def physics_loss(self, y_pred, t):
        """SEIR 方程式の残差をペナルティとして加算"""
        # 自動微分で dy/dt を計算
        y_pred.requires_grad_(True)
        dydt_pred = self.model(t, y_pred)
        dydt_auto = torch.autograd.grad(
            y_pred.sum(), t, create_graph=True
        )[0]
        return torch.mean((dydt_pred - dydt_auto) ** 2)

    def train_step(self, y0, t_span, y_observed, lambda_physics=0.1):
        self.optimizer.zero_grad()
        y_pred = odeint(self.model, y0, t_span, method='dopri5')

        # データフィッティング損失
        data_loss = torch.mean((y_pred[:, 2] - y_observed) ** 2)  # I compartment
        # 物理制約損失
        phys_loss = self.physics_loss(y_pred, t_span)
        # 合計損失
        loss = data_loss + lambda_physics * phys_loss

        loss.backward()
        self.optimizer.step()
        return loss.item(), data_loss.item(), phys_loss.item()
```

#### ジョブ定義（GPU）

```yaml
# jobs/pinn-seir.yml
$schema: https://azuremlschemas.azureedge.net/latest/commandJob.schema.json
experiment_name: infectious-disease-modeling
display_name: pinn-seir-training
command: >
  python models/pinn_seir.py
  --data_path ${{inputs.data}}
  --epochs ${{inputs.epochs}}
  --lr ${{inputs.lr}}
  --lambda_physics ${{inputs.lambda_physics}}
  --output_dir ${{outputs.model}}
  --checkpoint_dir ${{outputs.checkpoints}}
environment: azureml:idmodeling-env@latest
compute: azureml:cc-gpu-a100
inputs:
  data:
    type: uri_folder
    path: azureml:infectious-disease-raw@latest
  epochs: 500
  lr: 0.001
  lambda_physics: 0.1
outputs:
  model:
    type: uri_folder
  checkpoints:
    type: uri_folder
resources:
  instance_count: 1
```

#### チェックポイント管理

| 項目 | 設定値 |
|------|--------|
| 保存間隔 | 50 エポックごと |
| 保存先 | `outputs/checkpoints/` |
| 最大保持数 | 5 |
| Spot VM 再開 | ☐ resume from latest checkpoint 実装済み |

```python
# チェックポイント保存・復元
def save_checkpoint(model, optimizer, epoch, path):
    torch.save({
        'epoch': epoch,
        'model_state_dict': model.state_dict(),
        'optimizer_state_dict': optimizer.state_dict(),
    }, path)

def load_checkpoint(model, optimizer, path):
    checkpoint = torch.load(path)
    model.load_state_dict(checkpoint['model_state_dict'])
    optimizer.load_state_dict(checkpoint['optimizer_state_dict'])
    return checkpoint['epoch']
```

**完了基準**: ☐ ベースラインSEIR比で推論速度10倍以上改善 ☐ 予測精度（RMSE）改善 ☐ チェックポイント復元テスト成功

---

### 2.3 GNN による時空間感染動態モデル

**目標**: 国・地域をノード、人口移動パターンをエッジとした GNN で時空間的な感染伝播を予測する

#### モデル定義

```python
# models/gnn_epidemic.py
import torch
import torch.nn as nn
from torch_geometric.nn import GATConv, global_mean_pool
from torch_geometric.data import Data, DataLoader

class EpidemicGNN(nn.Module):
    """Graph Attention Network for spatio-temporal epidemic forecasting"""

    def __init__(self, node_features, hidden_dim=128, num_heads=4, forecast_horizon=14):
        super().__init__()
        self.forecast_horizon = forecast_horizon

        # Temporal encoder (GRU for time series)
        self.temporal_encoder = nn.GRU(
            input_size=node_features,
            hidden_size=hidden_dim,
            num_layers=2,
            batch_first=True
        )

        # Spatial encoder (Graph Attention)
        self.gat1 = GATConv(hidden_dim, hidden_dim, heads=num_heads, concat=False)
        self.gat2 = GATConv(hidden_dim, hidden_dim, heads=num_heads, concat=False)

        # Decoder
        self.decoder = nn.Sequential(
            nn.Linear(hidden_dim, hidden_dim),
            nn.ReLU(),
            nn.Linear(hidden_dim, forecast_horizon)
        )

    def forward(self, x_temporal, edge_index, edge_weight=None):
        # x_temporal: [num_nodes, seq_len, features]
        batch_size = x_temporal.size(0)

        # Temporal encoding
        _, h = self.temporal_encoder(x_temporal)  # h: [2, num_nodes, hidden]
        h = h[-1]  # Last layer hidden state: [num_nodes, hidden]

        # Spatial encoding via GAT
        h = self.gat1(h, edge_index, edge_attr=edge_weight)
        h = torch.relu(h)
        h = self.gat2(h, edge_index, edge_attr=edge_weight)

        # Decode to forecast
        forecast = self.decoder(h)  # [num_nodes, forecast_horizon]
        return forecast

def build_graph_data(country_features, adjacency, edge_weights):
    """PyG Data オブジェクトを構築"""
    edge_index = torch.tensor(adjacency, dtype=torch.long).t().contiguous()
    edge_weight = torch.tensor(edge_weights, dtype=torch.float)
    x = torch.tensor(country_features, dtype=torch.float)
    return Data(x=x, edge_index=edge_index, edge_attr=edge_weight)
```

#### ジョブ定義（GPU、マルチエポック）

```yaml
# jobs/gnn-epidemic.yml
$schema: https://azuremlschemas.azureedge.net/latest/commandJob.schema.json
experiment_name: infectious-disease-modeling
display_name: gnn-epidemic-training
command: >
  python models/gnn_epidemic.py
  --data_path ${{inputs.data}}
  --graph_path ${{inputs.graph}}
  --epochs ${{inputs.epochs}}
  --hidden_dim ${{inputs.hidden_dim}}
  --lr ${{inputs.lr}}
  --forecast_horizon ${{inputs.forecast_horizon}}
  --output_dir ${{outputs.model}}
  --checkpoint_dir ${{outputs.checkpoints}}
environment: azureml:idmodeling-env@latest
compute: azureml:cc-gpu-a100
inputs:
  data:
    type: uri_folder
    path: azureml:infectious-disease-raw@latest
  graph:
    type: uri_folder
    path: azureml://datastores/workspaceblobstore/paths/graph/
  epochs: 1000
  hidden_dim: 128
  lr: 0.0005
  forecast_horizon: 14
outputs:
  model:
    type: uri_folder
  checkpoints:
    type: uri_folder
resources:
  instance_count: 1
```

**推定学習時間**: A100 1台で約24–72時間/実験

**完了基準**: ☐ 14日先予測のRMSE算出 ☐ 国間の転移学習効果確認 ☐ ベースライン比較レポート

---

### 2.4 ハイパーパラメータ最適化

**目標**: PINN / GNN のハイパーパラメータを効率的に探索する

```yaml
# jobs/sweep-gnn.yml
$schema: https://azuremlschemas.azureedge.net/latest/sweepJob.schema.json
experiment_name: infectious-disease-modeling
display_name: gnn-hyperparam-sweep
sampling_algorithm: bayesian
search_space:
  lr:
    type: loguniform
    min_value: -5    # 1e-5
    max_value: -2    # 1e-2
  hidden_dim:
    type: choice
    values: [64, 128, 256]
  num_heads:
    type: choice
    values: [2, 4, 8]
  forecast_horizon:
    type: choice
    values: [7, 14, 28]
objective:
  goal: minimize
  primary_metric: val_rmse
limits:
  max_total_trials: 30
  max_concurrent_trials: 2
  timeout: 86400
trial: jobs/gnn-epidemic.yml
compute: azureml:cc-gpu-a100
```

```bash
az ml job create --file jobs/sweep-gnn.yml \
  -g rg-idmodeling-prod -w mlw-idmodeling-prod
```

**完了基準**: ☐ 最適ハイパーパラメータ確定 ☐ 最終モデルの再学習完了

---

## Phase 3: シミュレーション・介入戦略評価（Month 5–6）

### 3.1 強化学習による介入戦略最適化

**目標**: シミュレーション環境内で RL エージェントが最適な介入タイミング・強度を発見する

#### シミュレーション環境

```python
# envs/epidemic_env.py
import gymnasium as gym
import numpy as np

class EpidemicEnv(gym.Env):
    """SEIR ベースの感染症シミュレーション環境"""

    def __init__(self, population=1e7, horizon=180):
        super().__init__()
        self.population = population
        self.horizon = horizon

        # 行動空間: [ワクチン接種率, 行動制限強度, 検疫強度]
        self.action_space = gym.spaces.Box(
            low=np.array([0.0, 0.0, 0.0]),
            high=np.array([0.01, 1.0, 1.0]),  # 日次最大ワクチン接種率1%
            dtype=np.float32
        )

        # 観測空間: [S, E, I, R, Rt, 累積死亡, 経済コスト]
        self.observation_space = gym.spaces.Box(
            low=0, high=population, shape=(7,), dtype=np.float32
        )

    def step(self, action):
        vaccine_rate, lockdown_strength, quarantine_rate = action

        # 介入による感染率の変化
        beta_eff = self.beta * (1 - 0.7 * lockdown_strength)

        # SEIR ダイナミクスの1ステップ更新
        new_exposed = beta_eff * self.S * self.I / self.population
        new_infected = self.sigma * self.E
        new_recovered = self.gamma * self.I
        vaccinated = vaccine_rate * self.S

        self.S -= new_exposed + vaccinated
        self.E += new_exposed - new_infected
        self.I += new_infected - new_recovered
        self.R += new_recovered + vaccinated

        # 報酬: 感染者最小化 + 経済コスト最小化のトレードオフ
        health_cost = self.I / self.population
        economic_cost = lockdown_strength * 0.5
        reward = -(health_cost + 0.3 * economic_cost)

        self.t += 1
        done = self.t >= self.horizon
        obs = self._get_obs()
        return obs, reward, done, False, {}

    def reset(self, seed=None):
        super().reset(seed=seed)
        self.S = self.population - 100
        self.E = 50
        self.I = 50
        self.R = 0
        self.t = 0
        self.beta = 0.3
        self.sigma = 0.2
        self.gamma = 0.1
        return self._get_obs(), {}

    def _get_obs(self):
        rt = self.beta * self.S / (self.gamma * self.population)
        return np.array([self.S, self.E, self.I, self.R, rt, 0, 0], dtype=np.float32)
```

#### RL エージェントの学習

```python
# scripts/train_rl.py
from stable_baselines3 import PPO
from stable_baselines3.common.callbacks import CheckpointCallback
from envs.epidemic_env import EpidemicEnv
import mlflow

env = EpidemicEnv(population=1e7, horizon=180)

checkpoint_callback = CheckpointCallback(
    save_freq=10000,
    save_path="./outputs/checkpoints/",
    name_prefix="ppo_epidemic"
)

with mlflow.start_run(run_name="rl-intervention-optimization"):
    model = PPO(
        "MlpPolicy", env,
        learning_rate=3e-4,
        n_steps=2048,
        batch_size=64,
        n_epochs=10,
        verbose=1,
        tensorboard_log="./outputs/tb_logs/"
    )
    model.learn(total_timesteps=1_000_000, callback=checkpoint_callback)
    model.save("./outputs/models/ppo_epidemic_final")

    # 最適政策の評価
    obs, _ = env.reset()
    total_reward = 0
    for _ in range(180):
        action, _ = model.predict(obs, deterministic=True)
        obs, reward, done, _, _ = env.step(action)
        total_reward += reward
        if done:
            break

    mlflow.log_metric("total_reward", total_reward)
    mlflow.log_metric("final_infected_ratio", env.I / env.population)
```

#### ジョブ定義（GPU）

```yaml
# jobs/rl-intervention.yml
$schema: https://azuremlschemas.azureedge.net/latest/commandJob.schema.json
experiment_name: infectious-disease-modeling
display_name: rl-intervention-optimization
command: >
  python scripts/train_rl.py
  --total_timesteps ${{inputs.total_timesteps}}
  --output_dir ${{outputs.model}}
environment: azureml:idmodeling-env@latest
compute: azureml:cc-gpu-a100
inputs:
  total_timesteps: 1000000
outputs:
  model:
    type: uri_folder
```

**推定学習時間**: A100 1台で約50–150時間（100万ステップ）

**完了基準**: ☐ 最適介入政策の発見 ☐ ベースライン（介入なし/一律介入）比で報酬改善 ☐ 反事実シナリオ3パターン以上の評価

---

### 3.2 因果推論による介入効果の定量的評価

**目標**: 介入の因果的効果を推定し、反事実シナリオ分析を実施する

```python
# scripts/causal_analysis.py
import dowhy
from dowhy import CausalModel
import econml
from econml.dml import LinearDML
import pandas as pd

def estimate_intervention_effect(data: pd.DataFrame):
    """DoWhy + EconML による介入効果の因果推定"""

    # 因果モデルの構築
    model = CausalModel(
        data=data,
        treatment="lockdown_stringency",
        outcome="new_cases_per_million",
        common_causes=["population_density", "gdp_per_capita", "median_age",
                       "vaccination_rate", "previous_wave_immunity"],
        instruments=["neighboring_country_lockdown"]  # 操作変数
    )

    # 因果効果の推定
    identified = model.identify_effect()
    estimate = model.estimate_effect(
        identified,
        method_name="backdoor.econml.dml.LinearDML"
    )

    # 感度分析（ロバスト性チェック）
    refutation = model.refute_estimate(
        identified, estimate,
        method_name="random_common_cause"
    )

    return estimate, refutation
```

**完了基準**: ☐ ワクチン接種・行動制限の因果効果推定 ☐ 感度分析によるロバスト性確認 ☐ 反事実シナリオレポート

---

### 3.3 XAI による結果解釈

**目標**: モデル予測の解釈可能性を確保し、政策立案者向けの説明資料を作成する

```python
# scripts/explainability.py
import shap
import captum
from captum.attr import IntegratedGradients

# 1. SHAP による特徴量重要度
def compute_shap_values(model, X_test):
    explainer = shap.DeepExplainer(model, X_test[:100])
    shap_values = explainer.shap_values(X_test)
    shap.summary_plot(shap_values, X_test, show=False)
    plt.savefig("outputs/figures/shap_summary.png", dpi=150, bbox_inches='tight')

# 2. GNN のノード重要度（どの国が予測に最も影響するか）
def compute_node_importance(gnn_model, graph_data):
    ig = IntegratedGradients(gnn_model)
    attributions = ig.attribute(graph_data.x, target=0)
    # 国別の重要度スコアを可視化
    return attributions

# 3. 介入シナリオの可視化
def plot_intervention_scenarios(scenarios: dict, output_path: str):
    """複数介入シナリオの感染曲線を比較プロット"""
    fig, axes = plt.subplots(1, 3, figsize=(18, 6))
    for i, (name, curve) in enumerate(scenarios.items()):
        axes[i].plot(curve['I'], label='Infected')
        axes[i].set_title(name)
        axes[i].set_xlabel('Days')
        axes[i].set_ylabel('Infected')
    plt.tight_layout()
    plt.savefig(output_path, dpi=150, bbox_inches='tight')
```

**完了基準**: ☐ SHAP 特徴量重要度レポート ☐ GNN ノード重要度マップ ☐ 介入シナリオ比較図

---

## 4. 推論・評価

### 4.1 評価メトリクス

| メトリクス | ベースライン目標 | AI 統合モデル目標 | 実測値 | 判定 |
|-----------|---------------|-----------------|--------|------|
| RMSE（14日先予測） | 参考値として記録 | ベースライン比 30%改善 | | ☐ Pass / ☐ Fail |
| MAE（14日先予測） | 参考値として記録 | ベースライン比 30%改善 | | ☐ Pass / ☐ Fail |
| Rt 推定精度（MAPE） | < 20% | < 10% | | ☐ Pass / ☐ Fail |
| 介入効果推定の信頼区間 | — | 95% CI がゼロを含まない | | ☐ Pass / ☐ Fail |
| 推論速度（vs MCMC） | 基準値記録 | 10倍以上高速 | | ☐ Pass / ☐ Fail |

### 4.2 モデル登録

```bash
# 最良モデルの登録
az ml model create \
  --name epidemic-gnn-model \
  --version 1 \
  --path azureml://jobs/<job-id>/outputs/model \
  --type custom_model \
  --description "GNN-based spatio-temporal epidemic forecasting model" \
  -g rg-idmodeling-prod -w mlw-idmodeling-prod

az ml model create \
  --name pinn-seir-model \
  --version 1 \
  --path azureml://jobs/<job-id>/outputs/model \
  --type custom_model \
  --description "PINN/Neural ODE integrated SEIR model" \
  -g rg-idmodeling-prod -w mlw-idmodeling-prod

az ml model create \
  --name rl-intervention-model \
  --version 1 \
  --path azureml://jobs/<job-id>/outputs/model \
  --type custom_model \
  --description "PPO agent for intervention strategy optimization" \
  -g rg-idmodeling-prod -w mlw-idmodeling-prod
```

---

## 5. 再現性管理

### 5.1 再現性チェックリスト

| # | 項目 | 状態 |
|---|------|------|
| 1 | ランダムシード固定（`seed=42`） | ☐ |
| 2 | conda.yml / Dockerfile バージョン管理 | ☐ |
| 3 | Data Asset バージョン記録 | ☐ |
| 4 | ハイパーパラメータの MLflow 記録 | ☐ |
| 5 | 学習ジョブ ID の記録 | ☐ |
| 6 | GPU ドライバ / CUDA バージョンの記録 | ☐ |
| 7 | PyTorch / torch-geometric バージョン固定 | ☐ |
| 8 | torchdiffeq ソルバー設定の記録 | ☐ |

### 5.2 シード固定の実装

```python
import torch
import numpy as np
import random

def set_seed(seed=42):
    random.seed(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)
    torch.cuda.manual_seed_all(seed)
    torch.backends.cudnn.deterministic = True
    torch.backends.cudnn.benchmark = False
```

### 5.3 実験記録

| ラン | ジョブ ID | データバージョン | モデル | 主要メトリクス | メモ |
|------|----------|----------------|--------|--------------|------|
| Run 1 | | v1 | SEIR Baseline | RMSE: | 各国フィッティング |
| Run 2 | | v1 | PINN/Neural ODE | RMSE: | 物理制約モデル |
| Run 3 | | v1 | GNN (GAT) | RMSE: | 時空間モデル |
| Run 4 | | v1 | GNN Sweep Best | RMSE: | ハイパラ最適化後 |
| Run 5 | | v1 | RL (PPO) | Reward: | 介入最適化 |

---

## 6. GPU 利用時間の見積もりと管理

### 推定 GPU 時間（A100 換算）

| タスク | 推定時間 | 実績 |
|--------|---------|------|
| PINN/Neural ODE トレーニング（30–60モデル） | 100–480 hrs | |
| GNN トレーニング + ハイパラ探索 | 200–500 hrs | |
| RL シミュレーション | 100–300 hrs | |
| **合計** | **400–1,300 hrs** | |
| **予算上限**（Low-Priority $0.735/hr × ¥5M内） | **~1,160 hrs** | |

### コスト監視

```bash
# GPU 利用時間の確認
az ml compute show --name cc-gpu-a100 \
  --workspace-name mlw-idmodeling-prod \
  -g rg-idmodeling-prod \
  --query "properties.status"

# 予算アラートの確認
az consumption budget show \
  --budget-name budget-idmodeling-prod \
  -g rg-idmodeling-prod
```

---

## 7. 研究データマネジメント

- ☐ メタデータ付与（NII Research Data Cloud 準拠）
- ☐ データ公開方針: **オープン**（すべて公開サーベイランスデータに基づく）
- ☐ コード公開: GitHub リポジトリに MIT ライセンスで公開
- ☐ FAIR 原則適合状況の記録
- ☐ 研究成果報告書（Phase 6）への成果データ引用準備

---

> **⚠️ 免責事項**: 本文書は AI（SPReAD Builder）が生成した参考資料です。内容の正確性・完全性は保証されません。公的機関への提出前に、応募者ご自身の責任で内容を精査・修正してください。
