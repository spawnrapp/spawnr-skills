"""setup.sh points the CLI at a server before the login, and checks the login, not the file.

setup.sh runs with every installer and `spawnr` replaced by a shim that logs its
arguments, so it installs nothing and logs nobody in. The `spawnr` shim answers
`config get token` as spawnr 0.1.0 to 0.2.0 do, `(not logged in)` or a masked
token, and `config get base_url` with an address.
"""
from __future__ import annotations

import subprocess
from pathlib import Path

import pytest

SETUP_SH = Path(__file__).resolve().parents[1] / "setup.sh"
PROD = "https://api.spawnr.app"
INSTALLERS = ("pipx", "uv", "pip", "pip3", "python", "python3")


def run_setup(tmp_path, token="(not logged in)", **env):
    shims, home, log = tmp_path / "shims", tmp_path / "home", tmp_path / "calls.log"
    shims.mkdir()
    home.mkdir(exist_ok=True)
    for name in INSTALLERS:
        (shims / name).write_text(f'#!/bin/sh\necho "{name} $*" >> "{log}"\n')
    (shims / "spawnr").write_text(
        f'#!/bin/sh\necho "spawnr $*" >> "{log}"\n'
        f'[ "$1 $2 $3" = "config get token" ] && echo "{token}"\n'
        '[ "$1 $2 $3" = "config get base_url" ] && echo "https://saved.example.com"\n'
        "exit 0\n"
    )
    for shim in shims.iterdir():
        shim.chmod(0o755)
    # Built from nothing: no SPAWNR_* variable of the caller and no real HOME reach the script.
    result = subprocess.run(
        ["bash", str(SETUP_SH)],
        env={"PATH": f"{shims}:/usr/bin:/bin", "HOME": str(home), **env},
        cwd=tmp_path, capture_output=True, text=True,
    )
    assert result.returncode == 0, result.stderr
    return result, log.read_text().splitlines()


@pytest.mark.parametrize("env, url", [
    ({}, PROD),
    ({"SPAWNR_API_URL": ""}, PROD),
    ({"SPAWNR_API_URL": "https://spawnr.example.com"}, "https://spawnr.example.com"),
])
def test_fresh_machine_sets_the_address_before_the_login(tmp_path, env, url):
    _, calls = run_setup(tmp_path, SPAWNR_CONFIG_DIR=str(tmp_path / "cfg"), **env)
    assert calls == [
        "pipx install spawnr",
        f"spawnr config set base_url {url}",
        "spawnr config get token -o human",
        "spawnr login",
    ]


@pytest.mark.parametrize("config_dir", ["cfg", "home/.spawnr"])
def test_a_saved_address_is_kept_and_does_not_count_as_logged_in(tmp_path, config_dir):
    (tmp_path / config_dir).mkdir(parents=True)
    (tmp_path / config_dir / "config.toml").write_text('[profiles.default]\nbase_url = "https://self.example.com"\n')
    env = {"SPAWNR_CONFIG_DIR": str(tmp_path / config_dir)} if config_dir == "cfg" else {}
    result, calls = run_setup(tmp_path, SPAWNR_API_URL="https://other.example.com", **env)
    assert calls == ["pipx install spawnr", "spawnr config get base_url -o human", "spawnr config get token -o human", "spawnr login"]
    assert "then 'spawnr auth clear-key'" in result.stdout


def test_a_rerun_when_logged_in_skips_the_login(tmp_path):
    (tmp_path / "cfg").mkdir()
    (tmp_path / "cfg" / "config.toml").write_text('[profiles.default]\nbase_url = "https://api.spawnr.app"\n')
    result, calls = run_setup(tmp_path, token="eyJhbGci...abcd", SPAWNR_CONFIG_DIR=str(tmp_path / "cfg"))
    assert calls == ["pipx install spawnr", "spawnr config get base_url -o human", "spawnr config get token -o human"]
    assert "Already logged in" in result.stdout


def test_a_tilde_in_spawnr_config_dir_finds_the_saved_address(tmp_path):
    # The CLI expands a leading ~ in SPAWNR_CONFIG_DIR (expanduser), so setup.sh must look in the same file.
    (tmp_path / "home" / "work").mkdir(parents=True)
    (tmp_path / "home" / "work" / "config.toml").write_text('[profiles.default]\nbase_url = "https://self.example.com"\n')
    _, calls = run_setup(tmp_path, SPAWNR_CONFIG_DIR="~/work")
    assert calls == ["pipx install spawnr", "spawnr config get base_url -o human", "spawnr config get token -o human", "spawnr login"]
