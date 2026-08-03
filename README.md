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

## Решения и безопасность

| Решение | Зачем |
|--------|--------|
| REALITY вместо обычного TLS+своего сертификата | Сложнее детектировать как прокси; трафик похож на доступ к `SNI` |
| gRPC | Стабильный multiplexing, привычный для современных клиентов |
| Секреты только в `.env` | Репозиторий можно публиковать без UUID/ключей |
| `network_mode: host` | Проще проброс порта на VPS без лишнего NAT |
| Sniffing (http/tls/quic) | Корректная маршрутизация по домену назначения |
| Healthcheck + `xray run -test` | Быстрая проверка, что конфиг валиден после деплоя |
| Идемпотентный deploy | HR/повторный запуск не ломает уже выданную ссылку |

Дополнительно (за рамками минимума ТЗ, но полезно в проде): ограничить `shortIds`, сменить `SNI` на реально доступный с сервера сайт, firewall только на нужный порт, отдельный UUID на клиента, не светить `.env` в публичный git.

## Что отдать по результатам ТЗ

1. **Ссылка VLESS** с уже развёрнутого стенда (вывод `deploy.sh` / `connection.txt`)
2. **Этот репозиторий** — воспроизводимое развёртывание
3. При необходимости — рабочий `.env` отдельно (не в публичном git), чтобы поднять **тот же** инстанс с теми же credentials

Локальный `./deploy.sh` на машине без публичного IP поднимет контейнер, но для проверки Happ нужен VPS с белым адресом (или проброс порта).
