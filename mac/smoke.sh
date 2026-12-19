#!/bin/sh
# Starts the bundled service the way the app does, on a Mac that never ran Edge: ServiceOwner.swift itself,
# an empty home folder and a spare port. Usage: smoke.sh <folder holding magnitude-service and friends>
set -eu
here=$(cd "$(dirname "$0")" && pwd)
resources=$(cd "$1" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin" "$work/home"
for item in "$resources"/*; do ln -s "$item" "$work/bin/"; done
sed 's/"10100"/"10987"/' "$here/Sources/EdgeMac/ServiceOwner.swift" > "$work/ServiceOwner.swift"
cat > "$work/main.swift" <<'SWIFT'
import Foundation
struct ServiceError: LocalizedError { let message: String; var errorDescription: String? { message } }
func fail(_ message: String) -> Never { print("smoke:", message); exit(1) }
let owner = ServiceOwner()
do { try owner.start() } catch { fail(error.localizedDescription) }
var answered = false
for _ in 0..<60 where !answered && owner.isRunning {
    sleep(1)
    let curl = Process()
    curl.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
    curl.arguments = ["-sf", "-m", "2", "-o", "/dev/null", "http://127.0.0.1:10987/v1/models"]
    try! curl.run(); curl.waitUntilExit()
    answered = curl.terminationStatus == 0
}
owner.stop()
if !answered { fail("the service did not answer. Its log:\n" + ((try? String(contentsOfFile: NSHomeDirectory() + "/.magnitude/logs/service.log", encoding: .utf8)) ?? "none")) }
print("smoke: the service started from an empty home and answered")
SWIFT
swiftc "$work/ServiceOwner.swift" "$work/main.swift" -o "$work/bin/smoke"
CFFIXED_USER_HOME="$work/home" HOME="$work/home" "$work/bin/smoke"
