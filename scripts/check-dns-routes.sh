#!/usr/bin/env bash
# Сверяет A/AAAA из routes/dns-watch.txt со списком routes/tunnel-ipv4.txt.
# Ничего не записывает. Код 0 — новых адресов нет, код 1 — есть пробелы.
# DNS=1.1.1.1 ./scripts/check-dns-routes.sh [ещё.имя ...]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LIST="${LIST:-${ROOT}/routes/tunnel-ipv4.txt}"
NAMES="${NAMES:-${ROOT}/routes/dns-watch.txt}"
DNS="${DNS:-1.1.1.1}"

die() { printf 'Ошибка: %s\n' "$*" >&2; exit 2; }

[[ -f "${LIST}" ]] || die "Нет списка ${LIST}"
[[ -f "${NAMES}" ]] || die "Нет списка имён ${NAMES}"
command -v python3 >/dev/null || die "Нужен python3"
command -v dig >/dev/null || die "Нужен dig"

exec python3 - "${LIST}" "${NAMES}" "${DNS}" "$@" << 'PY'
import ipaddress, subprocess, sys

list_path, names_path, dns, *extra = sys.argv[1:]

nets = []
for lineno, raw in enumerate(open(list_path), 1):
    line = raw.split("#", 1)[0].strip()
    if not line:
        continue
    cidr = line.split()[0]
    try:
        nets.append(ipaddress.ip_network(cidr, strict=False))
    except ValueError:
        raise SystemExit(f"Строка {lineno} списка: неверная сеть {cidr}")

# Префиксы, которые scripts/wg-tunnel-routes.sh закрывает как недостижимые,
# чтобы клиент не ушёл на Cloudflare по IPv6 мимо туннеля.
v6_closed = [ipaddress.ip_network(c) for c in (
    "2400:cb00::/32",
    "2405:8100::/32",
    "2405:b500::/32",
    "2606:4700::/32",
    "2803:f800::/32",
    "2a06:98c0::/29",
    "2c0f:f248::/32",
)]

watch = []
for lineno, raw in enumerate(open(names_path), 1):
    line = raw.split("#", 1)[0].strip()
    if not line:
        continue
    parts = line.split()
    if len(parts) != 2:
        raise SystemExit(f"Строка {lineno} имён: нужно «имя метка», получено: {line}")
    watch.append((parts[0], parts[1]))
for name in extra:
    watch.append((name, "manual"))

def resolve(name, rr):
    try:
        out = subprocess.run(
            ["dig", "+time=3", "+tries=1", "+short", rr, name, "@" + dns],
            check=False, capture_output=True, text=True, timeout=8,
        )
    except subprocess.TimeoutExpired:
        return None, "таймаут"
    if out.returncode != 0:
        err = (out.stderr or out.stdout or "dig завершился с ошибкой").strip()
        return None, err
    addrs = []
    for line in out.stdout.splitlines():
        token = line.strip().rstrip(".")
        try:
            addrs.append(ipaddress.ip_address(token))
        except ValueError:
            continue
    return addrs, None

def covered(addr):
    return any(addr in net for net in nets)

missing = {}
missing_v6 = []
failed = []
seen_a = 0

for name, label in watch:
    v4, err = resolve(name, "A")
    if err:
        failed.append(f"{name} A: {err}")
    else:
        seen_a += len(v4)
        for addr in v4:
            if covered(addr):
                continue
            net = ipaddress.ip_network(f"{addr}/24", strict=False)
            bucket = missing.setdefault(net, {"labels": [], "addrs": []})
            if label not in bucket["labels"]:
                bucket["labels"].append(label)
            rec = f"{name} {addr}"
            if rec not in bucket["addrs"]:
                bucket["addrs"].append(rec)
    v6, err6 = resolve(name, "AAAA")
    if err6:
        failed.append(f"{name} AAAA: {err6}")
        continue
    for addr in v6:
        if any(addr in net for net in v6_closed):
            continue
        missing_v6.append(f"{name} {addr}")

print(f"DNS {dns}. Имён: {len(watch)}. Ответов A: {seen_a}.")
if not missing and not missing_v6 and not failed:
    print("Новых адресов нет: всё, что ответил DNS, уже закрыто списком туннеля.")
    raise SystemExit(0)

if missing:
    print("В списке туннеля нет этих сетей:")
    for net in sorted(missing, key=lambda n: (n.version, n.network_address.packed)):
        info = missing[net]
        print(f"{net} {','.join(info['labels'])}")
        for rec in info["addrs"]:
            print(f"  {rec}")
if missing_v6:
    print("IPv6 вне закрытых префиксов Cloudflare:")
    for rec in missing_v6:
        print(f"  {rec}")
if failed:
    print("Не удалось спросить DNS:")
    for rec in failed:
        print(f"  {rec}")
raise SystemExit(1)
PY
