# Xray — VLESS + REALITY + gRPC (Docker)

Тестовое задание: развёртывание Xray-сервера с VLESS, параметрами безопасности, проверкой и ссылкой для Happ.

## Стек

- **Docker Compose** — изоляция и простой перенос
- **Xray** (`teddysun/xray`)
- **VLESS** — лёгкий транспорт без лишней обёртки
- **REALITY** — TLS-маскировка под легитимный сайт (SNI)
- **gRPC** — транспорт поверх REALITY

## Быстрый старт

Требования: Docker, `docker-compose` (или плагин `docker compose`), `curl`, `envsubst` (пакет `gettext-base`), `openssl`.

```bash
git clone <repo-url>
cd <repo>
chmod +x deploy.sh
sudo ./deploy.sh
```

Скрипт:

1. Берёт существующий `.env` **или** генерирует UUID / REALITY-ключи / shortId
2. Рендерит `xray/config.json` из шаблона
3. Поднимает контейнер и проверяет конфиг (`xray run -test`)
4. Печатает VLESS-ссылку и сохраняет её в `connection.txt`

Повторный запуск **не** пересоздаёт секреты, если `.env` уже есть — ссылка остаётся стабильной.

### Свой `.env`

```bash
cp .env.example .env
# заполните UUID, ключи (или оставьте пустым SERVER_IP — определится сам)
./deploy.sh
```

## Структура

```text
.
├── docker-compose.yml
├── deploy.sh
├── .env.example          # шаблон переменных (без секретов)
├── .gitignore
├── README.md
└── xray/
    └── config.json.template
```

Файлы `.env`, `xray/config.json`, `connection.txt` — локальные, в git не попадают.

## Проверка

```bash
docker ps --filter name=xray-server
docker exec xray-server xray run -test -config /etc/xray/config.json
docker logs xray-server
```

Импорт: скопируйте VLESS-ссылку из вывода `deploy.sh` (или `connection.txt`) → Happ → добавить подписку/сервер из буфера.

Убедитесь, что порт из `.env` (`PORT`, по умолчанию `8443`) открыт на VPS (firewall / security group).
