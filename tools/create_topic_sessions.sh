#!/usr/bin/env bash
# 批量为 docs/memory 下的专题创建 kimi 会话,并把会话标题设置为专题名。
set -u
cd "C:/jhj/Develop/Project/my-demo-0712"

WORKDIR_KEY="wd_my-demo-0712_27f9af782227"
TOPICS="camera core-building-loop development-plan game-numbers godot-mcp main-scenario migration-record mine-scenario port-scenario static-assets ui-interaction validation-tools"

for t in $TOPICS; do
  out=$(kimi -p "你是本项目「$t」专题的专属会话,后续只处理该专题相关的开发与讨论。请阅读 docs/memory/$t.md,用一句话确认你已就绪。" 2>&1)
  sid=$(echo "$out" | grep -oE 'session_[0-9a-f-]{36}' | tail -1)
  if [ -z "$sid" ]; then
    echo "$t -> FAILED (no session id)"
    echo "$out" | tail -3
    continue
  fi
  SID="$sid" TITLE="$t" WKEY="$WORKDIR_KEY" python - <<'EOF'
import json, os, pathlib
p = pathlib.Path(os.path.expanduser(
    f"~/.kimi-code/sessions/{os.environ['WKEY']}/{os.environ['SID']}/state.json"))
d = json.loads(p.read_text(encoding="utf-8"))
d["title"] = os.environ["TITLE"]
d["isCustomTitle"] = True
p.write_text(json.dumps(d, ensure_ascii=False, indent=2), encoding="utf-8")
EOF
  echo "$t -> $sid OK"
done
echo "ALL DONE"
