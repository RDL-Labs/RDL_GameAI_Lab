# RDL GameAI Workbench (p5.js Viewer)

海辺の村を 3D で見る場合は [四軒村の観察画面](village/README.md) を参照。ローカルの [index.html](village/index.html) から、4人の記録を再生できる。

RDL_GameAI_Lab の状態をブラウザ上で視覚的に観測・検査する I6 Viewer です。Runtime の意思決定や RDL 状態を計算・変更しません。

## 境界契約 (Boundary Contract)

```text
Live Mode:    Pure Read-Only Observation (GET proxy only)
Fixture Mode: Local Toy Playback (Demonstration dynamics; no canonical authority)

Observed State != GUI Local Generated State
Raw Experience != Profile != Candidate != Canonical M_B
No Decision Authority; No Mutation Authority
```

- **Live Mode**: ランタイム（`127.0.0.1:8765`）から取得したスナップショットをそのまま射影・描画します。Playback（Run/Step/Reset）は明示的に無効化され、過剰リクエストを防ぐため2秒（2000ms）間隔で静かにポーリングします。
- **Fixture Mode**: オフラインでUI挙動・画面遷移を検証するためのローカル簡易再生（Toy Playback）です。生成される疑似状態はデモ用であり、RDL正規の知能決定や推論結果ではありません。

Live mode では Runtime が公開していない値を GUI 側で補完しません。world positionは引き続き未公開です。`--sleep-consolidation --fast-retrieval`利用時は、Runtimeが公開するS1-S4とF1 snapshotを表示します。`--luanti-outcome-learning`利用時は、選択agentのExperience、Local Bias、Sleep、Candidateとcanonical側のT1/model provenanceをGET-onlyで表示します。

Inspectorのcanonical欄も選択agentで絞ります。review pathからassessmentを、active/archive modelからmodel refを対応付け、`H`、`theta_eff`、`M_delta`、T1、cutoverを同じ個体の記録だけで表示します。他個体の最新記録へのfallbackは行いません。

## 起動

Live Runtime と同時に使う場合は同梱の read-only proxy を使います。

```bash
python -m runtime.bridge --sleep-consolidation --fast-retrieval
python gui-p5/serve.py
```

ブラウザで `http://127.0.0.1:8080` を開きます。`serve.py` は静的 GUI を配信し、`GET /runtime/*` だけを `127.0.0.1:8765` へ転送します。POST / PUT / PATCH / DELETE は 405 で拒否します。

Fixtureだけを見る場合も `python gui-p5/serve.py` で起動できます。

## 現在の画面

- **World View**: Fixture の有限空間投影。Liveで位置が未公開なら捏造せず未接続表示。
- **Agent / Source Inspector**: Agent表示に加え、Live GET endpointごとの取得可否を表示。
- **Sleep Memory**: S1 finite window と S2 Relation Profile。Profileカードを選択すると relation の predicate/object/polarity/strength を表示。
- **Provenance Lineage**: Raw Experience → S1 Window → S2 Profile → S3 Similarity → Cluster/Candidate → F1 Fast Retrieval を別オブジェクトとして表示。
- **Raw Experience Timeline**: Experienceをクリックして、S1/S2へsource chainを追跡。

## Live GET

Viewer は現行 bridgeから既存endpointに加え、`/v1/sleep-consolidation-snapshot`、`/v1/fast-retrieval-snapshot`、`/v1/luanti-outcome-snapshot`をread-only取得します。無効化されたopt-in policyの404は正常な「未公開/未有効」状態として表示します。

## F1以降

GUI側でSimilarity、Cluster、Candidate、Fast queryを生成することはありません。今後のCore同期表示もRuntimeのread-only snapshotだけを射影します。
