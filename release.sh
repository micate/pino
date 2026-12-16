#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ -z "$(git status --porcelain)" ]] || { echo "请从干净的提交构建" >&2; exit 1; }
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
build=$(plutil -extract CFBundleVersion raw Info.plist)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build" =~ ^[1-9][0-9]*$ ]]
notes="release-notes/$version.html"
latest=https://raw.githubusercontent.com/micate/pino/updates/Pino.zip
for page in README.md docs/index.html docs/changelog.html; do
    if ! grep -Fq "$latest" "$page" || grep -Eq 'Pino-[0-9.]+\.zip' "$page"; then
        echo "$page 请统一使用 $latest 下载最新版" >&2
        exit 1
    fi
done
[[ -s "$notes" ]] || { echo "请先填写 $notes" >&2; exit 1; }
bash changelog.sh | diff -u docs/changelog.html - || {
    echo "请运行 bash changelog.sh > docs/changelog.html 并提交官网更新日志" >&2
    exit 1
}
swift test
bash build.sh --universal
app=dist/release/Pino.app
archs=$(lipo -archs "$app/Contents/MacOS/Pino")
[[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]]
tools=.build/artifacts/sparkle/Sparkle/bin
[[ "$("$tools/generate_keys" --account dev.micate.Pino -p)" == "$(plutil -extract SUPublicEDKey raw Info.plist)" ]] || {
    echo "签名密钥与应用公钥不匹配" >&2
    exit 1
}
out=$(mktemp -d "$PWD/dist/feed.XXXXXX")
archive="Pino-$version.zip"
ditto -c -k --keepParent "$app" "$out/$archive"
cp "$notes" "$out/Pino-$version.html"
"$tools/generate_appcast" --account dev.micate.Pino --embed-release-notes \
    --download-url-prefix https://raw.githubusercontent.com/micate/pino/updates/ "$out"
feed="$out/appcast.xml"
[[ "$(xmllint --xpath 'boolean(//item/description[normalize-space()])' "$feed")" == true ]] || {
    echo "更新说明未嵌入 appcast.xml" >&2
    exit 1
}
signature=$(xmllint --xpath 'string(//enclosure/@*[local-name()="edSignature"])' "$feed")
[[ -n "$signature" ]]
"$tools/sign_update" --account dev.micate.Pino --verify "$out/$archive" "$signature"
echo "$out"
[[ ${1:-} == --publish ]] || exit 0
remote=$(git remote get-url origin)
repo="$out/repo"
if git ls-remote --exit-code origin refs/heads/updates; then
    git clone --depth 1 --single-branch -b updates "$remote" "$repo"
    previous=$(xmllint --xpath 'string(//item/*[local-name()="version"])' "$repo/appcast.xml")
    [[ "$build" -gt "$previous" && ! -e "$repo/$archive" ]] || { echo "请递增版本号与构建号" >&2; exit 1; }
else
    git init -b updates "$repo"
    git -C "$repo" remote add origin "$remote"
fi
cp "$feed" "$out/$archive" "$repo/"
cp "$out/$archive" "$repo/Pino.zip"
git -C "$repo" add appcast.xml "$archive" Pino.zip
git -C "$repo" -c user.name="$(git config user.name)" -c user.email="$(git config user.email)" commit -m "Publish Pino $version ($build)"
git fetch "$repo" refs/heads/updates
git push --atomic origin HEAD:refs/heads/main HEAD:refs/tags/v"$version" FETCH_HEAD:refs/heads/updates
