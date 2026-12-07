#!/usr/bin/env bash
# docs/auto-switch.html의 장면 데이터를 지금 엔진으로 다시 뽑는다.
# 장면 목록은 SimeTests/AutoSwitchTraceExport.swift에 있다.
set -Eeuo pipefail
cd "$(dirname "$0")/.."

out="$(mktemp -t sime-traces)"
log="$(mktemp -t sime-traces-log)"
trap 'rm -f "$out" "$log"' EXIT
TEST_RUNNER_SIME_TRACE_OUT="$out" xcodebuild -project Sime.xcodeproj -scheme Sime -destination 'platform=macOS' \
  -only-testing:SimeTests/AutoSwitchTraceExport test >"$log" 2>&1 || { tail -30 "$log" >&2; exit 1; }
[ -s "$out" ] || { echo "장면 데이터가 비었습니다: $out" >&2; exit 1; }

revision="$(git log -1 --format=%h -- Sime)"
python3 -I - "$out" docs/auto-switch.html "$revision" <<'EOF'
import json, sys
data_path, html_path, revision = sys.argv[1:]
data = json.load(open(data_path, encoding="utf-8"))
data["revision"] = revision
text = json.dumps(data, ensure_ascii=False, indent=1, sort_keys=True).replace("</", "<\\/")
html = open(html_path, encoding="utf-8").read()
start = '<script id="traces" type="application/json">'
begin = html.index(start) + len(start)
end = html.index("</script>", begin)
open(html_path, "w", encoding="utf-8").write(html[:begin] + "\n" + text + "\n" + html[end:])
EOF
echo "docs/auto-switch.html: 장면 $(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["scenes"]))' "$out")개"
