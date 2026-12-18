# エアギャップ環境向け Dev Container

GeoTools (Java 17 / Maven 3.9) をネットワークなしでビルドするための VS Code Dev Container です。

## 考え方

エアギャップ環境では「ベースイメージの pull」「apt」「Maven 依存のダウンロード」「VS Code Server と拡張機能のダウンロード」が
どれもできません。そこで **オンライン環境で全部入りのイメージを作り、`docker save` で持ち込みます**。

| 中身 | 入れ方 |
|---|---|
| JDK 17 / Maven 3.9.9 / git | ベースイメージ `maven:3.9.9-eclipse-temurin-17` |
| Maven 依存・プラグイン | イメージのビルド中に `mvn install` をフルで実行し、`~/.m2/repository` に取り込む |
| VS Code Server + Java 拡張 | 指定した VS Code の commit id のものを `~/.vscode-server` に入れておく |
| Maven 設定 | `~/.m2/settings.xml` を `<offline>true</offline>` にしておく |

## ファイル

```
.devcontainer/
├── Dockerfile               マルチステージ (base / prefetch / vscode / final)
├── Dockerfile.dockerignore  ビルドコンテキストから外すもの (.git, target)
├── devcontainer.json        ロード済みイメージを使う (ビルドはしない)
├── settings-offline.xml     コンテナ内の ~/.m2/settings.xml になる
└── scripts/
    ├── build-image.sh       [オンライン] イメージをビルドして tar.gz に書き出す
    └── load-image.sh        [エアギャップ] tar.gz を docker load する
```

## 手順

### 1. オンライン環境

```bash
# エアギャップ側の VS Code の commit id を確認しておく (Help > About、または `code --version` の 2 行目)
.devcontainer/scripts/build-image.sh \
  --platform linux/amd64 \
  --vscode-commit <エアギャップ側のcommit id>
```

- `.devcontainer/dist/geotools-airgap-dev_latest-linux-amd64.tar.gz` (と `.sha256`) ができます。
- GeoTools 全体をフルビルドするので、かなり時間がかかります (環境によって数十分〜1 時間以上)。
- Apple Silicon の Mac で `linux/amd64` 向けにビルドすると、エミュレーションになるのでさらに遅くなります。
  ARM のエアギャップ機を使うなら `--platform linux/arm64` を指定してください。
- エアギャップ機のユーザーの UID/GID が 1000 でなければ `--uid` と `--gid` で合わせてください。
- ビルドでいつも使うプロファイル (例: `-Pjts`) があるなら、`--mvn-args "-Pjts"` を付けて依存を取り込んでおいてください。

### 2. 持ち込むもの

- `.devcontainer/dist/*.tar.gz` と `*.sha256`
- このリポジトリ一式 (`.devcontainer/` を含む)

### 3. エアギャップ環境

```bash
.devcontainer/scripts/load-image.sh .devcontainer/dist/geotools-airgap-dev_latest-linux-amd64.tar.gz
```

VS Code でリポジトリを開き、**Dev Containers: Reopen in Container** を実行します。
VS Code 本体と Dev Containers 拡張は、ホスト側に VSIX などで先に入れておいてください。

コンテナ内では次のようにビルドします。

```bash
mvn install -DskipTests       # settings.xml が offline=true なので -o は付けなくてよい
mvn install                   # テストも実行する場合
mvn install -pl modules/library/main -am   # 一部のモジュールだけビルドする場合
```

## ローカル (オンライン) で実行・テストする

エアギャップに持ち込む前に、手元のマシンでビルドとテストを確認する方法です。
やり方は 2 通りあります。

### A. ホストで直接ビルドする (Dev Container なし)

必要なもの: JDK 17 以上、Maven 3.8 以上 (3.x 系。4.x は不可)。リポジトリに `mvnw` は入っていません。

```bash
# macOS (Homebrew) の例
brew install maven
java -version && mvn -v      # JDK 17+ / Maven 3.8+ であることを確認

# リポジトリのルートで
mvn install -DskipTests      # まずテストなしで全体をビルド (初回は依存のダウンロードで時間がかかる)
```

オンラインなので `settings-offline.xml` は使いません (ホストの `~/.m2/settings.xml` がそのまま使われます)。

### B. Dev Container をローカルで動かす (持ち込む前の動作確認)

エアギャップで使うのと同じイメージを手元で作り、ネットワークを切った状態でビルドできるかを確かめます。

```bash
# Apple Silicon の Mac なら arm64 にするとエミュレーションなしで速い
# (持ち込み用には、改めてエアギャップ機のアーキテクチャでビルドする)
.devcontainer/scripts/build-image.sh --platform linux/arm64
```

`build-image.sh` は `docker build` で `geotools-airgap-dev:latest` をローカルに作るので、
同じマシンで使うだけなら `load-image.sh` は不要です。

> `devcontainer.json` は Dockerfile をビルドせず `"image"` を参照するだけなので、
> イメージを作る前に Reopen in Container すると
> `Error response from daemon: No such image: geotools-airgap-dev:latest` になります。
> `docker images geotools-airgap-dev` でイメージがあることを確認してから開いてください。

- **VS Code から使う**: リポジトリを開いて **Dev Containers: Reopen in Container**。
  `code --version` からローカルの commit id が自動で入るので、VS Code Server もそのまま使えます。
  エアギャップを再現したい場合は、`devcontainer.json` の `"--network=none"` のコメントを外してから開きます。
- **VS Code なしで使う**: `docker run` で直接 Maven を実行します。

  ```bash
  docker run --rm -it --network=none \
    -v "$PWD":/workspaces/test-geotools -w /workspaces/test-geotools \
    geotools-airgap-dev:latest \
    mvn install -DskipTests
  ```

  `--network=none` でも依存の不足なくビルドが通れば、イメージへの取り込みは成功しています。

### テストの実行

ここからのコマンドは A (ホスト) でも B (コンテナ内) でも同じです。
モジュールをまたいで依存しているので、**先に一度ルートで `mvn install -DskipTests` を済ませておいてください**。

```bash
# 全テスト (非常に時間がかかる)
mvn install

# 1 モジュールだけ (例: gt-main)
mvn test -pl modules/library/main

# 1 クラス / 1 メソッドだけ
mvn test -pl modules/library/main -Dtest=StyleTest
mvn test -pl modules/library/main -Dtest='StyleTest#font'

# 依存モジュールもまとめてビルドしつつ、特定のテストだけ実行する場合
# (ほかのモジュールに該当するテストがなくても失敗させない)
mvn install -pl modules/library/main -am \
  -Dtest=StyleTest -Dsurefire.failIfNoSpecifiedTests=false
```

テスト結果は各モジュールの `target/surefire-reports/` に出力されます。

補足:

- このプロジェクトはビルドのたびに Spotless (`spotless.action=apply`) でソースを**自動整形**します。
  作業ツリーを書き換えたくない場合は `-Dspotless.apply.skip=true` を付けてください。
- 画像比較のテストが環境 (フォントなど) の違いで失敗する場合は `-Pskip.image.tests` で外せます。
- 外部 URL にアクセスするテストは通常スキップされます。オンライン環境 (A) でそれらも動かしたい場合だけ
  `-Ponline` を付けます (B のイメージには依存を取り込んでいないので使えません)。
- VS Code の Test Explorer (Java Test Runner 拡張) からも、クラス・メソッド単位でテストを実行・デバッグできます。

## 注意点

- **VS Code の commit id はホストとイメージで一致している必要があります。**
  ずれていると、Dev Containers が VS Code Server をダウンロードしようとして失敗します。
  エアギャップ側の VS Code を更新したら、イメージも作り直してください。
- イメージには外部の依存 (test スコープを含む) に加えて、GeoTools 自身の SNAPSHOT (`org/geotools`、tests jar を含む) も入っています。
  そのため `-pl` で一部のモジュールだけビルドしても、テスト用の依存を取りに行って失敗することはありません。
  `build-image.sh --drop-gt-artifacts` で作ったイメージでは `org/geotools` を取り除いているので、
  まず一度ルートで `mvn install` するか、`-am` を付けてください。
- イメージのビルドの最後に、ネットワークを切った状態 (`RUN --network=none`) で
  `mvn clean install -DskipTests` を実行して、エアギャップ環境でビルドが通ることを確認しています。
  依存が足りなければイメージのビルド自体が失敗します (`--no-verify` で省略可)。
- 依存を取り込むときにテストは実行していません (surefire のプロバイダの解決だけしています)。
  テストの一部は外部の URL (OGC のスキーマ、WMS など) を参照するので、エアギャップ環境では失敗することがあります。
  `-Ponline` や `-Pextensive.tests` などのプロファイルは、取り込みもしていないので使えません。
- `docs` / `release` / `pmd` / `spotbugs` / `errorprone` / `checkstyle` / `jacoco` などのプロファイルを使う場合は、
  `--mvn-args "-Pdocs,..."` で取り込みを追加してください。
- 社内に Maven ミラー (Nexus など) がある場合は、`settings-offline.xml` の `offline` を `false` にし、
  `mirror` の部分を有効にして使うこともできます。
- イメージをもとに Dev Containers が UID 調整用のレイヤーをビルドしようとして失敗する場合は、
  `devcontainer.json` に `"updateRemoteUserUID": false` を足し、`--uid` / `--gid` で UID をホストに合わせてください。
