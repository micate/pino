#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

cat <<'HTML'
<!doctype html>
<!-- 由 changelog.sh 生成，请编辑 release-notes 下的版本说明。 -->
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>更新日志 · Pino</title>
  <link rel="icon" href="assets/pino.png">
  <link rel="stylesheet" href="style.css">
</head>
<body>
  <header>
    <a class="brand" href="./"><img src="assets/pino.png" alt="">Pino</a>
    <nav>
      <a href="./">返回首页</a>
      <a href="https://raw.githubusercontent.com/micate/pino/updates/Pino.zip">下载最新版 ↓</a>
    </nav>
  </header>
  <main class="history">
    <h1>更新日志</h1>
HTML

cd release-notes
printf '%s\n' *.html | sort -t. -k1,1nr -k2,2nr -k3,3nr |
while read -r file; do
    version=$(basename "$file" .html)
    echo "    <section id=\"v$version\">"
    echo "      <h2><a href=\"#v$version\">v$version</a></h2>"
    sed 's/^/      /' "$file"
    echo '    </section>'
done

cat <<'HTML'
  </main>
  <footer><b>Pino for macOS</b><a href="https://github.com/micate/pino">GitHub ↗</a><a href="https://github.com/micate/pino/issues">反馈问题 ↗</a></footer>
</body>
</html>
HTML
