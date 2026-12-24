#!/bin/bash
# Builds the web app. Fails instead of shipping a build without its Supabase
# configuration: a build that renders a setup message to real visitors is worse
# than a failed build.
set -euo pipefail
: "${SUPABASE_URL:?SUPABASE_URL must be set (project URL)}"
: "${SUPABASE_ANON_KEY:?SUPABASE_ANON_KEY must be set (anon key)}"
BASE="${1:-/}"
flutter build web --release -t lib/main_connected.dart --base-href "$BASE" \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY"
# No service worker: a cached bundle from an older deploy is what leaves a
# blank page after a release, and this app does not need offline caching.
python3 - <<'PYEOF'
import re, pathlib
for f in pathlib.Path('build/web').glob('flutter_bootstrap.js'):
    t = f.read_text()
    t = re.sub(r'serviceWorkerVersion:\s*"[^"]*"', 'serviceWorkerVersion: null', t)
    f.write_text(t)
PYEOF
rm -f build/web/flutter_service_worker.js
# The build must carry the project host, and must not carry the setup string.
grep -q "supabase.co" build/web/main.dart.js || { echo "build is missing SUPABASE_URL"; exit 1; }
if grep -q "Set SUPABASE_URL and SUPABASE_ANON_KEY" build/web/main.dart.js; then echo "build still contains the setup string"; exit 1; fi
# The entrance script is versioned so a browser cannot keep playing a cached
# copy of an older entrance after a deploy. The query is rewritten to this
# build's hash of raxon-intro.js.
python3 - <<'PYEOF'
import hashlib, pathlib, re
js = pathlib.Path('build/web/raxon-intro.js')
idx = pathlib.Path('build/web/index.html')
if js.exists() and idx.exists():
    v = hashlib.sha256(js.read_bytes()).hexdigest()[:12]
    t = idx.read_text()
    t2 = re.sub(r'raxon-intro\.js(\?v=[0-9a-f]+)?', 'raxon-intro.js?v=' + v, t)
    if t2 != t:
        idx.write_text(t2)
        print('intro script versioned:', v)
    else:
        print('intro script tag not found in index.html')
PYEOF
echo "web build ok: $BASE"
