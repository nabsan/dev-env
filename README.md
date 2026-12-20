# dev-env

Docker Desktop on Windows/WSL2 で使うローカル開発環境です。

この環境はサービスごとに `docker-compose.yml` を分け、共通 Docker network `dev-net` で接続します。

- `pgvector`: naishare 用 PostgreSQL + pgvector
- `flowise`: Flowise
- `openwebui`: Open WebUI
- `jupyter`: GPU-enabled JupyterLab workspace
- `ollama`: Docker 外のホスト側 Ollama を利用

## 構成

```text
dev-env/
  .env
  README.md
  network/
    create-network.sh
  pgvector/
    docker-compose.yml
    db/
      data/
      init/
        000_create_flowise_db.sh
        001_extensions.sql
        002_schema.sql
  flowise/
    docker-compose.yml
  openwebui/
    docker-compose.yml
```

## ポート

| Service | Host URL / Port | Container |
| --- | --- | --- |
| Flowise | http://localhost:3000 | `flowise:3000` |
| Open WebUI | http://localhost:3001 | `openwebui:8080` |
| PostgreSQL | `localhost:5433` | `pgvector01:5432` |
| Ollama | http://localhost:11434 | host machine |

## 環境変数

共通の環境変数は `dev-env/.env` に置きます。

重要: compose ファイルは `dev-env/pgvector` や `dev-env/flowise` などのサブディレクトリから実行するため、必ず `--env-file ..\.env` を付けて起動します。

```powershell
docker compose --env-file ..\.env up -d
```

主な変数:

```text
NAISHARE_DB_NAME
NAISHARE_DB_USER
NAISHARE_DB_PASSWORD
NAISHARE_DB_PORT

FLOWISE_DB_NAME
FLOWISE_DB_USER
FLOWISE_DB_PASSWORD
```

現在の想定では、PostgreSQL コンテナ内に以下の 2 DB を作ります。

| 用途 | DB 名 | 作成方法 |
| --- | --- | --- |
| naishare | `NAISHARE_DB_NAME` | `POSTGRES_DB` により自動作成 |
| Flowise | `FLOWISE_DB_NAME` | `db/init/000_create_flowise_db.sh` により初期作成 |

## 初回起動

PowerShell で実行します。

```powershell
cd S:\tools\codex
docker network create dev-net
```

すでに `dev-net` がある場合は、作成エラーが出ても問題ありません。

### 1. PostgreSQL / pgvector

```powershell
cd S:\tools\codex\dev-env\pgvector
docker compose --env-file ..\.env up -d
```

確認:

```powershell
docker compose --env-file ..\.env ps
docker logs pgvector01
```

`pgvector01` が `healthy` になれば OK です。

### 2. Flowise

```powershell
cd S:\tools\codex\dev-env\flowise
docker compose --env-file ..\.env up -d
```

アクセス:

```text
http://localhost:3000
```

Flowise は Docker network 内で PostgreSQL に接続します。

```text
DATABASE_HOST=pgvector01
DATABASE_PORT=5432
DATABASE_NAME=${FLOWISE_DB_NAME}
```

### 3. Open WebUI

```powershell
cd S:\tools\codex\dev-env\openwebui
docker compose --env-file ..\.env up -d
```

アクセス:

```text
http://localhost:3001
```

Open WebUI はホスト側 Ollama に接続します。

```text
OLLAMA_BASE_URL=http://host.docker.internal:11434
```

## DB 作成の仕組み

`pgvector` コンテナの初回作成時だけ、`dev-env/pgvector/db/init` のスクリプトが実行されます。

- `000_create_flowise_db.sh`: `FLOWISE_DB_NAME` の DB を追加作成
- `001_extensions.sql`: naishare DB に `vector` extension を作成
- `002_schema.sql`: naishare DB に notes / chunks などのテーブルを作成

注意: `db/init` の内容は、空の `db/data` で PostgreSQL が初期化されるときだけ実行されます。既存の `db/data` がある状態で compose を再起動しても、初期化スクリプトは再実行されません。

## DB を初期化し直す

環境変数ミスなどで DB を作り直したい場合は、コンテナを削除し、`db/data` を退避してから再起動します。

```powershell
cd S:\tools\codex

docker rm -f flowise naishare-postgres pgvector01

cd S:\tools\codex\dev-env\pgvector\db

if (Test-Path -LiteralPath '.\data') {
  Rename-Item -LiteralPath '.\data' -NewName ("data_bad_env_{0}" -f (Get-Date -Format yyyyMMdd_HHmmss))
}

cd S:\tools\codex\dev-env\pgvector
docker compose --env-file ..\.env up -d

cd S:\tools\codex\dev-env\flowise
docker compose --env-file ..\.env up -d
```

この手順では古いデータは削除せず、`data_bad_env_yyyyMMdd_HHmmss` の名前で退避します。

## DB 確認

2 つの DB が作られているか確認します。

```powershell
docker exec pgvector01 psql -U nabvecdbadmin -d nabvecdb -tAc "SELECT datname FROM pg_database WHERE datname IN ('nabvecdb','flowisedb') ORDER BY datname;"
```

期待値:

```text
flowisedb
nabvecdb
```

naishare DB の pgvector extension を確認します。

```powershell
docker exec pgvector01 psql -U nabvecdbadmin -d nabvecdb -c "SELECT extname FROM pg_extension WHERE extname = 'vector';"
```

## 停止

個別に止める場合:

```powershell
cd S:\tools\codex\dev-env\flowise
docker compose --env-file ..\.env down

cd S:\tools\codex\dev-env\pgvector
docker compose --env-file ..\.env down

cd S:\tools\codex\dev-env\openwebui
docker compose --env-file ..\.env down
```

## DB利用時
```powershell
docker exec -it pgvector01 /bin/bash
psql -U nabvecdbadmin -d nabvecdb
\c flowisedb
\dt
```



## 現在のコンテナ確認

```powershell
docker container ls
```

期待する主なコンテナ:

```text
flowise
pgvector01
openwebui
```

## 注意点

- PostgreSQL のデータは bind mount の `dev-env/pgvector/db/data` に保存されます。
- `docker compose down -v` では、この bind mount の中身は消えません。
- 初期化スクリプトを再実行したい場合は、`db/data` を退避または削除してから起動します。
- Flowise から DB へ接続するときは、ホストの `localhost:5433` ではなく Docker network 上の `pgvector01:5432` を使います。
- ホスト上のアプリから DB へ接続するときは `127.0.0.1:5433` を使います。
