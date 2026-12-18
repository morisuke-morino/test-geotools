# syntax=docker/dockerfile:1
# ↑ この 1 行目は「パーサーディレクティブ」という特別な行で、普通のコメントではない。
#   どのバージョンの Dockerfile 文法で読むかを Docker に伝えている。
#   必ずファイルの先頭に置く必要がある (前に空行やコメントがあると無効になる)。
#   ※ ビルドのたびに Docker Hub から docker/dockerfile:1 を取得するため、
#     ネットにつながる環境でビルドする前提で書いている。
#
# =====================================================================
#  GeoTools エアギャップ用 開発コンテナイメージ
# =====================================================================
#
# ■ そもそも Dockerfile とは？
#   「コンテナイメージの作り方」を上から順に書いた手順書。
#   1 行が 1 つの命令 (FROM, RUN, COPY ...) で、上から順番に実行される。
#   命令ごとに「レイヤー」というスナップショットが作られ、それが積み重なって
#   最終的なイメージになる。
#
# ■ このイメージの使い方 (全体の流れ)
#   1. インターネットにつながる PC でこの Dockerfile をビルドする
#      (.devcontainer/scripts/build-image.sh)
#   2. できたイメージを docker save でファイル (tar.gz) に書き出す
#   3. ファイルをエアギャップ環境 (ネットにつながらない環境) へ持ち込む
#   4. docker load でイメージを取り込み、VS Code の Dev Container で使う
#   エアギャップ側ではこの Dockerfile をビルドしない (ダウンロードができないため)。
#
# ■ マルチステージビルド
#   この Dockerfile には FROM が 4 回出てくる。FROM から次の FROM までを
#   「ステージ」と呼び、それぞれに AS で名前を付けている。
#
#     base     : Java 17 + Maven + git などの基本的な道具をそろえる
#     prefetch : ソースを一度ビルドして、必要なライブラリ (Maven の依存) を
#                ダウンロードしておく
#     vscode   : VS Code Server と拡張機能を入れておく (任意)
#     final    : 上の 3 つから「必要なものだけ」をコピーした最終イメージ
#
#   最終イメージ (final) には prefetch で使ったソースコードやビルド結果は
#   入らない。必要なファイルだけを取り出せるので、イメージが小さくなる。
#
#            ┌──────────┐
#            │   base   │
#            └────┬─────┘
#        ┌────────┼──────────┐
#        ▼        ▼          ▼
#   ┌─────────┐ ┌────────┐ ┌───────┐
#   │prefetch │ │ vscode │ │ final │ ← prefetch と vscode から
#   └────┬────┘ └───┬────┘ └───────┘   必要なファイルをコピー
#        └──────────┴───────────▲
# =====================================================================


# ---------------------------------------------------------------------
# ARG = ビルド時に外から値を渡せる「変数」。
#   docker build --build-arg MAVEN_IMAGE=xxx のように上書きできる。
#   ここ (最初の FROM より前) に書いた ARG は、FROM の行でだけ使える。
#
# maven:3.9.9-eclipse-temurin-17 は Docker Hub 公式の Maven イメージで、
#   Maven 3.9.9 と Java 17 (Eclipse Temurin 版の JDK) が入っている。
#   GeoTools は Java 17 以上、Maven 3.8 以上 4.0 未満が必要 (pom.xml の
#   maven-enforcer-plugin でチェックされている) なので、これを土台にする。
# ---------------------------------------------------------------------
ARG MAVEN_IMAGE=maven:3.9.9-eclipse-temurin-17


########################################################################
# ステージ 1: base
#   すべてのステージの土台。開発に必要な基本ツールとユーザーを用意する。
########################################################################

# FROM = 「どのイメージを元にするか」の指定。AS base でこのステージに名前を付ける。
FROM ${MAVEN_IMAGE} AS base

# このステージで使う変数。FROM の後に書いた ARG は、そのステージの中でだけ有効。
#   USERNAME : コンテナ内で作るユーザー名
#   USER_UID : そのユーザーの ID 番号 (UID)
#   USER_GID : そのユーザーのグループ ID 番号 (GID)
# UID/GID をホスト (自分の PC) のユーザーとそろえると、ホストのフォルダを
# コンテナにマウントしたときに「ファイルの所有者が違って書き込めない」
# という問題が起きにくくなる。
ARG USERNAME=vscode
ARG USER_UID=1000
ARG USER_GID=1000

# RUN = コンテナの中でシェルコマンドを実行する。
#   行末の「\」は「次の行に続く」という意味で、長いコマンドを読みやすく分けている。
#   「&&」は「前のコマンドが成功したら次を実行」という意味。
#   1 つの RUN にまとめると、レイヤーが 1 つで済むのでイメージが小さくなる。
#
# 実行している内容:
#   apt-get update          : パッケージ一覧を最新にする (Ubuntu のパッケージ管理)
#   apt-get install ...     : 必要なツールを入れる
#       --no-install-recommends : 推奨パッケージまでは入れない (サイズを抑える)
#       DEBIAN_FRONTEND=noninteractive : インストール中に質問されて止まらないようにする
#     git             : ソース管理 (GeoTools のビルドでコミット ID を埋め込むのにも使う)
#     sudo            : 一般ユーザーが管理者権限でコマンドを実行するため
#     less, vim-tiny  : ファイルを見る・編集するための最低限のツール
#     procps          : ps, top などのプロセス確認コマンド
#     curl            : ファイルのダウンロード (vscode ステージで使う)
#     ca-certificates : HTTPS 通信で使う証明書
#     unzip           : zip の展開
#     locales         : 言語設定 (日本語や英語の文字コード)
#     fontconfig      : フォント設定 (Java の画像描画系のテストで必要になることがある)
#   rm -rf /var/lib/apt/lists/* : パッケージ一覧のキャッシュを消してイメージを小さくする
#   sed ... /etc/locale.gen     : ja_JP.UTF-8 と en_US.UTF-8 を有効にする
#                                 (設定ファイルの先頭の「#」を外してコメント解除している)
#   locale-gen                  : 有効にした言語設定を実際に作る
#   git config --system --add safe.directory '*'
#       : git には「自分以外が持ち主のフォルダでは動かない」という安全機能がある。
#         ホストからマウントしたフォルダは持ち主がずれることがあるので、
#         すべてのフォルダを信頼するように設定して、エラーで止まらないようにする。
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      git sudo less vim-tiny procps curl ca-certificates unzip locales fontconfig \
 && rm -rf /var/lib/apt/lists/* \
 && sed -i 's/^# *\(ja_JP.UTF-8\)/\1/; s/^# *\(en_US.UTF-8\)/\1/' /etc/locale.gen \
 && locale-gen \
 && git config --system --add safe.directory '*'

# 一般ユーザー (vscode) を作る。
#   コンテナの中で root (管理者) のまま作業すると、作ったファイルが root の持ち物に
#   なってしまい、ホスト側で消せない・編集できないといった問題が起きやすい。
#   そのため普段の作業用に一般ユーザーを作る。
#
# 実行している内容:
#   userdel -r ubuntu : 元のイメージ (Ubuntu 24.04 系) には UID 1000 の「ubuntu」
#                       ユーザーが最初からいる。同じ UID 1000 のユーザーは作れないので、
#                       いれば削除する。いなければ何もしない (|| true で失敗を無視)。
#   groupadd          : グループを作る
#   useradd           : ユーザーを作る
#       -m            : ホームディレクトリ (/home/vscode) も作る
#       -s /bin/bash  : ログイン時のシェルを bash にする
#   /etc/sudoers.d/... : このユーザーがパスワードなしで sudo を使えるようにする
#   chmod 0440        : sudoers ファイルは権限が 0440 でないと sudo が受け付けない
RUN if id -u ubuntu >/dev/null 2>&1; then userdel -r ubuntu || true; fi \
 && groupadd --gid ${USER_GID} ${USERNAME} \
 && useradd --uid ${USER_UID} --gid ${USER_GID} -m -s /bin/bash ${USERNAME} \
 && echo "${USERNAME} ALL=(root) NOPASSWD:ALL" > /etc/sudoers.d/${USERNAME} \
 && chmod 0440 /etc/sudoers.d/${USERNAME}

# ENV = 環境変数を設定する。ARG と違い、イメージの中に残り、
#   コンテナを起動したあとも有効。
#   LANG / LC_ALL : 文字コードを UTF-8 にする (日本語のファイル名や表示が化けないように)
#   MAVEN_OPTS    : Maven を動かす Java に渡すオプション。
#                   -Xmx2g = 使えるメモリの上限を 2GB にする
#                   (GeoTools は大きいので、少ないとメモリ不足で落ちることがある)
ENV LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8 \
    MAVEN_OPTS="-Xmx2g"


########################################################################
# ステージ 2: prefetch
#   GeoTools を一度ビルドして、必要なライブラリやプラグインを全部ダウンロードしておく。
#   エアギャップ環境ではダウンロードできないので、ここで「先回り」して集めておく。
#   ※ このステージはインターネット接続が必要。
########################################################################

# base ステージを元にして、新しいステージ prefetch を始める
FROM base AS prefetch

# ダウンロードしたライブラリの保存先 (Maven では「ローカルリポジトリ」と呼ぶ)。
#   普段は ~/.m2/repository だが、あとで final ステージにコピーしやすいように
#   決まった場所 (/opt/m2/repository) を使う。
ENV M2_PREFETCH=/opt/m2/repository

# WORKDIR = 作業ディレクトリ (cd 先) を決める。なければ作られる。
WORKDIR /src

# COPY = ビルドする PC 側のファイルをイメージの中にコピーする。
#   「.」はビルドコンテキスト (build-image.sh ではリポジトリのルート) を指す。
#   .git や target フォルダは Dockerfile.dockerignore で除外しているので
#   コピーされない (サイズの節約)。
COPY . /src

# 外から追加の Maven オプションを渡すための変数。
#   例: build-image.sh --mvn-args "-Pjts" とすると、jts プロファイルで使う
#       ライブラリもダウンロードされる。
ARG MVN_EXTRA_ARGS=""

# GeoTools 自身の成果物 (org/geotools 以下の SNAPSHOT jar や tests jar) を
# イメージに残すかどうか。
#   true  (既定) : 残す。エアギャップ側で「mvn install -pl <モジュール>」のように
#                  一部のモジュールだけビルドしても、他モジュールの jar や
#                  テスト用の tests jar (gt-main:tests など) が手元にあるので失敗しない。
#   false        : 消す (以前の動作)。イメージは少し小さくなるが、エアギャップ側では
#                  必ずルートで mvn install するか、-am を付ける必要がある。
#                  付けないと「テストで使う gt-xxx:tests が見つからない」ため
#                  ネットに取りに行こうとして失敗する。
ARG KEEP_GEOTOOLS_ARTIFACTS=true

# Maven でビルドして、ライブラリを集める。4 つの段階に分かれている。
#
# 【1】 mvn ... clean install
#   GeoTools 全体をビルドする。ビルドの途中で必要なライブラリや Maven プラグインが
#   すべてダウンロードされる。これが「集める」作業の本体。
#     -B                       : バッチモード (色や対話なしで、ログ向けの出力にする)
#     -ntp                     : ダウンロードの進み具合を表示しない (ログが長くなりすぎないように)
#     -Dmaven.repo.local=...   : ダウンロード先を /opt/m2/repository にする
#     -Dtest=__none__          : 存在しないテスト名を指定して、テストを 1 つも実行しない。
#     -Dsurefire.failIfNoSpecifiedTests=false
#                              : 「指定したテストが見つからない」というエラーを出さない。
#     clean                    : エアギャップ側で mvn clean install したときに
#                                maven-clean-plugin がないと失敗するので、ここで取得しておく。
#   ※ -DskipTests ではなく -Dtest=__none__ にしているのがポイント。
#     -DskipTests でも test スコープの依存は解決されるが、-Dtest=__none__ なら
#     テストのコンパイル + surefire の起動まで進むので、テスト側で使う
#     ライブラリ・プラグインを取りこぼしにくい。
#   ※ 実行するテストが 0 件だと surefire はテスト実行用の部品 (JUnit プロバイダ) を
#     ダウンロードしないので、【3】で個別に取得する。
#
# 【2】 mvn ... dependency:resolve-plugins dependency:go-offline
#   【1】で取りこぼしたものがあれば補う、念のための作業。
#   go-offline は test スコープを含むすべての依存を解決する。
#     -DexcludeReactor=true : GeoTools 自身のモジュールは対象外にする
#     || true               : これが失敗しても全体を止めない (補助的な作業のため。
#                             取りこぼしがあれば後の【検証】ステップで必ず失敗する)
#
# 【3】 mvn dependency:get (surefire の JUnit プロバイダ)
#   surefire はテスト実行時に、使う JUnit に合わせたプロバイダを動的に取得する。
#   これがないと、エアギャップ側で mvn install (テストあり) が
#   「surefire-junit4:jar:3.5.3 ... in offline mode」で失敗する。
#     surefire-junit4         : JUnit 4 のテスト (GeoTools のほとんど)
#     surefire-junit47        : JUnit 4 + parallel 設定 (jdbc-hana など)
#     surefire-junit-platform : JUnit 5 のテスト
#     junit-platform-launcher : JUnit 5 の実行に必要 (junit-bom 5.14.4 に合わせる)
#   ※ pom.xml の surefire や junit-bom のバージョンを変えたら、ここも合わせること。
#
# 【4】 後片付け
#   rm -rf .../org/geotools : KEEP_GEOTOOLS_ARTIFACTS=false のときだけ、
#                             【1】でビルドした GeoTools 自身の成果物を消す。
#   *.lastUpdated           : ダウンロードに失敗した記録のファイル。残っていると
#                             Maven が「前に失敗した」と判断してしまうので消す。
#   resolver-status.properties : 最後に更新を確認した時刻などの記録。不要なので消す。
RUN mvn -B -ntp -Dmaven.repo.local=${M2_PREFETCH} \
        -Dtest=__none__ -Dsurefire.failIfNoSpecifiedTests=false \
        ${MVN_EXTRA_ARGS} \
        clean install \
 && (mvn -B -ntp -Dmaven.repo.local=${M2_PREFETCH} \
        dependency:resolve-plugins dependency:go-offline -DexcludeReactor=true \
        ${MVN_EXTRA_ARGS} || true) \
 && for a in org.apache.maven.surefire:surefire-junit4:3.5.3 \
             org.apache.maven.surefire:surefire-junit47:3.5.3 \
             org.apache.maven.surefire:surefire-junit-platform:3.5.3 \
             org.junit.platform:junit-platform-launcher:1.14.4 ; do \
      mvn -B -ntp -Dmaven.repo.local=${M2_PREFETCH} \
          org.apache.maven.plugins:maven-dependency-plugin:3.8.1:get -Dartifact=$a || exit 1 ; \
    done \
 && if [ "${KEEP_GEOTOOLS_ARTIFACTS}" != "true" ]; then rm -rf ${M2_PREFETCH}/org/geotools; fi \
 && find ${M2_PREFETCH} -name '*.lastUpdated' -delete \
 && find ${M2_PREFETCH} -name 'resolver-status.properties' -delete

# 【検証】エアギャップ環境と同じ条件で mvn clean install -DskipTests を実行する。
#   RUN --network=none : この RUN だけネットワークを完全に切って実行する
#                        (= エアギャップ環境の再現)。
#   -s settings-offline.xml : エアギャップ側の ~/.m2/settings.xml と同じ設定
#                             (offline=true) を使う。
#   ここで「... in offline mode」や「Could not resolve dependencies」で失敗したら、
#   集めたライブラリに足りないものがあるということ。イメージは作られないので、
#   壊れたイメージをエアギャップ側へ持ち込んでしまうことを防げる。
#   エラーに出た artifact を【3】の dependency:get の一覧に追加して再ビルドする。
#   VERIFY_OFFLINE=false にするとこの検証を省略する (ビルド時間の短縮用)。
ARG VERIFY_OFFLINE=true
RUN --network=none \
    if [ "${VERIFY_OFFLINE}" != "true" ]; then echo "skip offline verification"; exit 0; fi \
 && mvn -B -ntp -Dmaven.repo.local=${M2_PREFETCH} \
        -s /src/.devcontainer/settings-offline.xml \
        -DskipTests \
        ${MVN_EXTRA_ARGS} \
        clean install \
 && if [ "${KEEP_GEOTOOLS_ARTIFACTS}" != "true" ]; then rm -rf ${M2_PREFETCH}/org/geotools; fi \
 && find ${M2_PREFETCH} -name '*.lastUpdated' -delete \
 && find ${M2_PREFETCH} -name 'resolver-status.properties' -delete


########################################################################
# ステージ 3: vscode
#   VS Code Server (コンテナの中で動く VS Code の本体) と拡張機能を入れておく。
#
#   通常、Dev Container を開くと VS Code が自動で VS Code Server を
#   コンテナにダウンロードする。エアギャップ環境ではそれができないので、
#   ここであらかじめ入れておく。
#   ※ このステージはインターネット接続が必要。
########################################################################

FROM base AS vscode

# VSCODE_COMMIT : エアギャップ側で使う VS Code の「commit id」(バージョンを表す英数字)。
#   VS Code で「ヘルプ > バージョン情報」、またはコマンド `code --version` の
#   2 行目で確認できる。
#   ホストの VS Code とコンテナの VS Code Server の commit id が一致しないと
#   接続できないので注意。空のときは VS Code Server を入れない。
# VSCODE_QUALITY : stable (通常版) か insider (先行版) か
# VSCODE_EXTENSIONS : 入れておく拡張機能の ID 一覧 (スペース区切り)
#   vscjava.vscode-java-pack       : Java 開発用拡張のまとめ (下のものを含む)
#   redhat.java                    : Java の言語サポート (補完やエラー表示)
#   vscjava.vscode-maven           : Maven のサポート
#   vscjava.vscode-java-debug      : デバッガ
#   vscjava.vscode-java-test       : テストの実行
#   vscjava.vscode-java-dependency : プロジェクトの依存関係の表示
#   redhat.vscode-xml              : XML (pom.xml など) の編集サポート
# TARGETARCH : Docker が自動で設定する変数で、イメージの CPU の種類
#   (amd64 = Intel/AMD, arm64 = Apple Silicon や ARM サーバー)。
#   宣言するだけで値は自動で入る。
ARG VSCODE_COMMIT=""
ARG VSCODE_QUALITY=stable
ARG VSCODE_EXTENSIONS="vscjava.vscode-java-pack redhat.java vscjava.vscode-maven vscjava.vscode-java-debug vscjava.vscode-java-test vscjava.vscode-java-dependency redhat.vscode-xml"
ARG USERNAME=vscode
ARG TARGETARCH

# USER = ここから下のコマンドを実行するユーザーを切り替える。
#   VS Code Server は vscode ユーザーのホーム (/home/vscode) に入れるので、
#   vscode ユーザーとして実行し、ファイルの持ち主も vscode にする。
USER ${USERNAME}

# VS Code Server のダウンロードと拡張機能のインストール。
#   set -eux : -e = エラーが出たらすぐ止める
#              -u = 定義されていない変数を使ったらエラーにする
#              -x = 実行するコマンドをログに表示する (トラブル調査用)
#   1. 保存先フォルダ ~/.vscode-server を作る
#      (VSCODE_COMMIT が空でも作る。final ステージでコピーするときにフォルダがないと
#      エラーになるため)
#   2. VSCODE_COMMIT が空なら、ここで終わる (exit 0 = 正常終了)
#   3. CPU の種類を VS Code のダウンロード URL で使う名前に変換する
#      (Docker では amd64 だが、VS Code では x64 と呼ぶ)
#   4. ~/.vscode-server/bin/<commit id>/ に VS Code Server を展開する。
#      Dev Containers 拡張は、ここに目的の commit id のサーバーがあれば
#      ダウンロードせずにそのまま使う。
#        curl -fsSL : -f 失敗時はエラー、-s 進み具合を非表示、
#                     -S エラーは表示、-L リダイレクトに従う
#        | tar -xz  : ダウンロードした .tar.gz をそのまま展開する
#        --strip-components=1 : アーカイブの一番上のフォルダを取り除いて展開する
#   5. VS Code Server に付いている code-server コマンドで、拡張機能を 1 つずつ
#      マーケットプレイスからインストールする
RUN set -eux; \
    mkdir -p /home/${USERNAME}/.vscode-server; \
    if [ -z "${VSCODE_COMMIT}" ]; then echo "VSCODE_COMMIT not set: skip VS Code Server"; exit 0; fi; \
    case "${TARGETARCH:-amd64}" in \
      amd64) VS_ARCH=x64 ;; \
      arm64) VS_ARCH=arm64 ;; \
      *) echo "unsupported arch ${TARGETARCH}"; exit 1 ;; \
    esac; \
    SERVER_DIR=/home/${USERNAME}/.vscode-server/bin/${VSCODE_COMMIT}; \
    mkdir -p "${SERVER_DIR}"; \
    curl -fsSL "https://update.code.visualstudio.com/commit:${VSCODE_COMMIT}/server-linux-${VS_ARCH}/${VSCODE_QUALITY}" \
      | tar -xz -C "${SERVER_DIR}" --strip-components=1; \
    for ext in ${VSCODE_EXTENSIONS}; do \
      "${SERVER_DIR}/bin/code-server" \
        --extensions-dir /home/${USERNAME}/.vscode-server/extensions \
        --install-extension "${ext}"; \
    done


########################################################################
# ステージ 4: final (最終イメージ)
#   エアギャップ環境へ持ち込むのはこのステージ。
#   base の上に、prefetch と vscode で用意したものだけをコピーする。
#   (build-image.sh では docker build --target final でこのステージを指定している)
########################################################################

FROM base AS final

# ARG はステージをまたぐと引き継がれないので、使うステージごとに宣言し直す必要がある
ARG USERNAME=vscode

# COPY --from=<ステージ名> = 別のステージで作ったファイルをコピーする。
#   --chown=vscode:vscode = コピー先のファイルの持ち主を vscode ユーザーにする
#   (指定しないと root の持ち物になり、vscode ユーザーが書き込めなくなる)
#
# 1) prefetch で集めた Maven のライブラリ一式
#    → Maven の標準の保存場所 ~/.m2/repository に置く
COPY --from=prefetch --chown=${USERNAME}:${USERNAME} /opt/m2/repository /home/${USERNAME}/.m2/repository

# 2) vscode ステージで入れた VS Code Server と拡張機能
COPY --from=vscode   --chown=${USERNAME}:${USERNAME} /home/${USERNAME}/.vscode-server /home/${USERNAME}/.vscode-server

# 3) オフライン用の Maven 設定ファイル (settings-offline.xml)
#    → Maven が読み込む ~/.m2/settings.xml として置く。
#      offline=true が書いてあるので、Maven がインターネットに接続しようとしなくなる。
#    ※ このファイルはビルドする PC 側のリポジトリからコピーしている
COPY --chown=${USERNAME}:${USERNAME} .devcontainer/settings-offline.xml /home/${USERNAME}/.m2/settings.xml

# コンテナを起動したときのデフォルトのユーザーを vscode にする
USER ${USERNAME}

# コンテナを起動したときの作業ディレクトリ。
#   Dev Container では、ホストのリポジトリが /workspaces/<フォルダ名> にマウントされる
#   (devcontainer.json の workspaceFolder で指定している)。
WORKDIR /workspaces
