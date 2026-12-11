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

resolvers = []
for item in (dns, "1.1.1.1", "8.8.8.8", "9.9.9.9"):
    if item not in resolvers:
        resolvers.append(item)

def dig_once(name, rr, server, tcp):
    cmd = ["dig", "+time=4", "+tries=2", "+short", rr, name, "@" + server]
    if tcp:
        cmd = ["dig", "+tcp", "+time=5", "+tries=1", "+short", rr, name, "@" + server]
    try:
        out = subprocess.run(
            cmd, check=False, capture_output=True, text=True, timeout=12,
        )
    except subprocess.TimeoutExpired:
        return None, "таймаут"
    text = (out.stdout or "") + (out.stderr or "")
    addrs = []
    for line in out.stdout.splitlines():
        token = line.strip().rstrip(".")
        if not token or token.startswith(";"):
            continue
        try:
            addrs.append(ipaddress.ip_address(token))
        except ValueError:
            continue
    if addrs:
        return addrs, None
    if out.returncode != 0 or "timed out" in text or "no servers could be reached" in text:
        err = " ".join(text.split())
        return None, err or "dig завершился с ошибкой"
    return [], None

def resolve(name, rr):
    last = "нет ответа"
    for server in resolvers:
        for tcp in (False, True):
            addrs, err = dig_once(name, rr, server, tcp)
            if err is None:
                if server != resolvers[0] or tcp:
                    fallback.append(f"{name} {rr}: {server}" + (" tcp" if tcp else ""))
                return addrs, None
            last = err
            if "timed out" not in last and "no servers could be reached" not in last and last != "таймаут":
                return None, last
    return None, last

def covered(addr):
    return any(addr in net for net in nets)

missing = {}
missing_v6 = []
failed = []
fallback = []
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
if fallback:
    print("Повтор через другой сервер или TCP:")
    for rec in fallback:
        print(f"  {rec}")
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
