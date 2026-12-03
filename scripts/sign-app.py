#!/usr/bin/env python3
"""Sign builds with the project's persistent, trusted local development identity."""

import pathlib
import shlex
import shutil
import subprocess
import sys

project = pathlib.Path(__file__).resolve().parent.parent
signing = pathlib.Path.home() / "Library" / "Application Support" / "DesktopLivingRoom" / "Signing"
previous_location = project / ".build" / "signing"
if not signing.exists() and previous_location.is_dir():
    signing.parent.mkdir(parents=True, exist_ok=True)
    shutil.move(str(previous_location), str(signing))
keychain = signing / "development.keychain-db"
stable_keychain = pathlib.Path.home() / "Library" / "Keychains" / "DesktopLivingRoomDevelopment.keychain-db"
password_file = signing / "password"
if not keychain.is_file() or not password_file.is_file():
    if keychain.exists() or password_file.exists():
        sys.exit("本机固定签名配置不完整，请恢复 DesktopLivingRoom/Signing 中的证书和密码文件。")
    print("使用临时本地签名。更新构建后，macOS 可能需要重新授权辅助功能。")
    subprocess.run(["codesign", "--force", "--deep", "--sign", "-", sys.argv[1]], check=True)
    subprocess.run(["codesign", "--verify", "--strict", sys.argv[1]], check=True)
    sys.exit(0)

password = password_file.read_text().strip()

stable_keychain.parent.mkdir(parents=True, exist_ok=True)
if not stable_keychain.exists():
    subprocess.run(["security", "create-keychain", "-p", password, str(stable_keychain)], check=True)
    subprocess.run([
        "security", "import", str(signing / "identity.p12"), "-k", str(stable_keychain),
        "-P", password, "-T", "/usr/bin/codesign"
    ], check=True, stdout=subprocess.DEVNULL)
    subprocess.run([
        "security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:",
        "-s", "-k", password, str(stable_keychain)
    ], check=True, stdout=subprocess.DEVNULL)

unlock = subprocess.run([
    "security", "unlock-keychain", "-p", password, str(stable_keychain)
], capture_output=True, text=True)
if unlock.returncode:
    sys.exit(
        "无法解锁稳定签名钥匙串。为避免更换应用签名并使辅助功能授权失效，已停止构建。\n"
        + unlock.stderr.strip()
    )

previous = shlex.split(subprocess.check_output(["security", "list-keychains", "-d", "user"], text=True))
try:
    search_list = list(dict.fromkeys(previous + [str(stable_keychain)]))
    subprocess.run(["security", "list-keychains", "-d", "user", "-s", *search_list], check=True)
    subprocess.run([
        "codesign", "--force", "--deep", "--keychain", str(stable_keychain),
        "--sign", "Desktop Living Room Local Development", sys.argv[1]
    ], check=True)
finally:
    subprocess.run(["security", "list-keychains", "-d", "user", "-s", *previous], check=True)

subprocess.run(["codesign", "--verify", "--strict", sys.argv[1]], check=True)
