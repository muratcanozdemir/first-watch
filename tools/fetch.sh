#!/bin/sh
# Download what the demos run on, check it, and put it where mdBook will copy it
# from. Nothing here is committed. Usage: tools/fetch.sh
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
vendor=$root/doc/demo/vendor
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# npm NAME VERSION SHA512 FILE...: take those files from a published package.
npm_files() {
	name=$1 version=$2 digest=$3
	shift 3
	mkdir -p "$work/$name" "$vendor/$name"
	curl -sSfL -o "$work/$name.tgz" "https://registry.npmjs.org/$name/-/${name##*/}-$version.tgz"
	[ "$(openssl dgst -sha512 -binary "$work/$name.tgz" | openssl base64 -A)" = "$digest" ] ||
		{ echo "$name $version: checksum mismatch" >&2; exit 1; }
	tar -xzf "$work/$name.tgz" -C "$work/$name"
	for file; do cp "$work/$name/package/$file" "$vendor/$name/"; done
}

npm_files pyodide 314.0.8 '74Wq1kXOC+CCEzAfxuRAO701nAcCMLjf8NrwvWpu8S41dVMXwXmLQ05dYB+F4e46AdnGo0oq7YHSVUpHsoarLQ==' \
	pyodide.mjs pyodide.asm.mjs pyodide.asm.wasm python_stdlib.zip pyodide-lock.json

# The models are copied, not rewritten, so a demo runs the code that is tested.
mkdir -p "$root/doc/demo/py"
cp "$root"/src/*.py "$root/doc/demo/py/"
