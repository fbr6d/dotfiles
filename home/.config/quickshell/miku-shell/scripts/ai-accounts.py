"""로그인한 AI 계정별 주간 사용량 (Quickshell AI 알약 클릭 패널용, 2026-12-07)

- 미쿠 프로필(~/.hermes/profiles/miku) 계정 풀의 Claude(anthropic)·Codex(openai-codex) 계정을 하나씩 읽는다.
- 읽기 전용: 토큰을 갱신하거나 계정을 쉬게(bench) 하지 않는다. 토큰·이메일은 출력하지 않는다.
- 실행: hermes 내장 파이썬(-I)으로 부른다. 알약을 클릭해 패널을 열 때만 돈다.
- 사용량 API는 자주 부르면 429(Too Many Requests)를 낸다 → 계정마다 마지막 성공값을 캐시
  (~/.cache/miku-shell/ai-accounts.json)에 두고 2분 안에는 다시 묻지 않는다. 실패하면 캐시 값 + "N분 전 값".
출력: {"accounts": [{"provider": "Claude"|"Codex", "name", "active"(지금 쓰는 계정), "pct"(정수|null),
        "left"(초기화까지 남은 시간 글|""), "level"(green|blue|peach|red|none), "note"(오류·한도 글|""),
        선택: "session_pct"·"session_left"(Claude 5시간 창, 12-08 #🚨사용량 채널용)}]}
"""
import datetime
import io
import json
import os
import sys
import contextlib

os.environ["HERMES_HOME"] = os.path.expanduser("~/.hermes/profiles/miku")
sys.path.insert(0, os.path.expanduser("~/.hermes/hermes-agent"))
import hermes_bootstrap  # noqa: E402,F401  hermes 패키지 경로(ruamel 등) 준비

NOW = datetime.datetime.now(datetime.timezone.utc)
CACHE = os.path.expanduser("~/.cache/miku-shell/ai-accounts.json")
FRESH_S = 120
NAME = {"anthropic-oauth-2": "leejaeik"}
PROVIDERS = (("anthropic", "Claude"), ("openai-codex", "Codex"))


def level(p):
    if p is None:
        return "none"
    return "green" if p < 30 else "blue" if p < 60 else "peach" if p < 85 else "red"


def left(dt):
    if not dt:
        return ""
    if isinstance(dt, (int, float)):
        dt = datetime.datetime.fromtimestamp(dt, datetime.timezone.utc)
    s = int((dt - NOW).total_seconds())
    if s <= 0:
        return "곧 초기화"
    d, h, m = s // 86400, s % 86400 // 3600, s % 3600 // 60
    return f"{d}일 {h}시간 남음" if d else f"{h}시간 {m}분 남음" if h else f"{m}분 남음"


def session_win(snapshot):
    """스냅샷에서 5시간 창의 (쓴 %, 초기화 시각) 또는 None (Claude만 있음, 한도 걸린 계정은 없음)"""
    for w in getattr(snapshot, "windows", None) or []:
        label = str(getattr(w, "label", "") or "").lower()
        if ("session" in label or "5h" in label or "5-hour" in label) and getattr(w, "used_percent", None) is not None:
            return w.used_percent, getattr(w, "reset_at", None)
    return None


def weekly(snapshot):
    """스냅샷에서 주간 창의 (쓴 %, 초기화 시각)"""
    best = None
    for w in getattr(snapshot, "windows", None) or []:
        label = str(getattr(w, "label", "") or "").lower()
        pct = getattr(w, "used_percent", None)
        if pct is None:
            continue
        if "week" in label or "7" in label or best is None:
            best = (pct, getattr(w, "reset_at", None))
            if "week" in label:
                break
    return best


def account_uuid(slug, e, cache):
    """Claude 로그인(credential)이 실제로 어느 계정인지(계정 uuid). 같은 계정에 로그인이 두 번 있으면
    판에 한 줄로 합치려고 쓴다(2026-12-27). 하루 한 번만 묻고 캐시(cache['who'])에 둔다. 실패하면 None."""
    if slug != "anthropic":
        return None
    who = cache.setdefault("who", {})
    w = who.get(e.id) or {}
    if w.get("uuid") and NOW.timestamp() - w.get("at", 0) < 86400:
        return w["uuid"]
    try:
        import urllib.request
        req = urllib.request.Request("https://api.anthropic.com/api/oauth/profile", headers={
            "Authorization": "Bearer " + (e.runtime_api_key or ""),
            "anthropic-beta": "oauth-2025-04-20",
            "User-Agent": "claude-cli/2.0.0 (external, cli)",
        })
        acc = json.load(urllib.request.urlopen(req, timeout=10)).get("account") or {}
        u = acc.get("uuid")
        mail = acc.get("email") or acc.get("email_address") or ""
    except Exception:
        u, mail = None, ""
    if u:
        who[e.id] = {"uuid": u, "at": NOW.timestamp(), "name": mail.split("@")[0] if mail else ""}
        return u
    return w.get("uuid")  # 묻기 실패면 예전 값이라도


def account_name(e, cache):
    """계정 이메일 @ 앞부분(예: wormholework). 모르면 ''. (12-27: 라벨에 붙인 별명이 실제 계정과 달라 헷갈림)"""
    return ((cache.get("who") or {}).get(e.id) or {}).get("name") or ""


def load_cache():
    try:
        return json.load(open(CACHE))
    except (OSError, ValueError):
        return {}


def save_cache(c):
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    tmp = CACHE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(c, f)
    os.replace(tmp, CACHE)


def main():
    out = []
    cache = load_cache()
    now = NOW.timestamp()
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
        from agent.credential_pool import load_pool
        from agent.account_usage import fetch_account_usage
        for slug, pname in PROVIDERS:
            try:
                pool = load_pool(slug)
                entries = sorted(pool.entries(), key=lambda e: e.priority)
            except Exception:
                continue
            active_set = False
            seen = {}  # 계정 uuid → out 안의 줄 번호 (같은 계정 로그인 여러 개 → 한 줄)
            for e in entries:
                label = e.label or ""
                name = NAME.get(label, label.split("-")[0] or label)
                row = {"provider": pname, "name": name, "active": False, "pct": None,
                       "left": "", "level": "none", "note": ""}
                reset_err = e.last_error_reset_at
                limited = e.last_status == "exhausted" and (reset_err or 0) > NOW.timestamp()
                key = f"{slug}:{e.id}"
                c = cache.get(key) or {}
                wk = None
                if c and now - c.get("at", 0) < FRESH_S:
                    wk = (c["pct"], c.get("reset"))
                else:
                    try:
                        snap = fetch_account_usage(slug, base_url=getattr(e, "base_url", None),
                                                   api_key=e.runtime_api_key, read_only=True, identity_id=e.id)
                    except Exception:
                        snap = None
                    got = weekly(snap) if snap else None
                    if got:
                        reset = got[1].timestamp() if got[1] else None
                        # 5시간 칸은 Claude만. Codex는 창이 하나뿐일 때 Hermes가 'Session'이라 붙여서(무료 요금제의 월 한도 등)
                        # 같은 값이 주간·5시간 두 줄로 나왔다 (2027-01-02)
                        ses = session_win(snap) if slug == "anthropic" else None
                        cache[key] = {"pct": got[0], "reset": reset, "at": now,
                                      "s_pct": ses[0] if ses else None,
                                      "s_reset": ses[1].timestamp() if ses and ses[1] else None}
                        wk = (got[0], reset)
                        c = cache[key]
                    elif c:
                        wk = (c["pct"], c.get("reset"))
                        mins = int((now - c.get("at", now)) // 60)
                        row["note"] = f"{mins}분 전"
                if wk:
                    row["pct"] = int(round(wk[0]))
                    row["left"] = left(wk[1])
                    if c and c.get("s_pct") is not None:
                        row["session_pct"] = int(round(c["s_pct"]))
                        row["session_left"] = left(c.get("s_reset"))
                elif limited:
                    row["pct"] = 100
                    row["left"] = left(reset_err)
                else:
                    row["note"] = "조회 실패"
                if limited and not row["left"]:
                    row["left"] = left(reset_err)
                # 100%인 계정은 Hermes가 한도 오류를 받고 다음 계정으로 넘어가므로 '지금 계정'이 아니다 (12-08)
                full = row["pct"] is not None and row["pct"] >= 100
                if not limited and not full and not active_set and e.last_status != "dead":
                    row["active"] = active_set = True
                row["level"] = level(row["pct"])
                uid = account_uuid(slug, e, cache)
                real = account_name(e, cache)
                if real:  # Claude는 실제 계정 이메일 이름을 쓴다 (NAME 별명보다 우선)
                    row["name"] = real
                if uid and uid in seen:
                    first = out[seen[uid]]
                    first["logins"] = first.get("logins", 1) + 1
                    if real:
                        first["name"] = real
                    # 같은 계정이니 숫자도 같다 → 비었거나 'N분 전'(캐시) 값이면 방금 받은 쪽으로 바꾼다
                    if row.get("pct") is not None and (first.get("pct") is None or (first.get("note") and not row.get("note"))):
                        for k in ("pct", "left", "level", "note", "session_pct", "session_left"):
                            if k in row:
                                first[k] = row[k]
                    if row["active"]:
                        first["active"] = True
                    continue
                if uid:
                    seen[uid] = len(out)
                out.append(row)
    try:
        save_cache(cache)
    except OSError:
        pass
    print(json.dumps({"accounts": out}, ensure_ascii=False))


main()
