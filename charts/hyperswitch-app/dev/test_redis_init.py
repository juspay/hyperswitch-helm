"""Run with Python 3, PyYAML and Helm after fetching the chart dependencies."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

import yaml


def render(*settings):
    """Return the Redis init container for each rendered workload."""
    cmd = ["helm", "template", "check", str(Path(__file__).resolve().parents[1])]
    for setting in (
        "redisMiscConfig.checkRedisIsUp.initContainer.maxAttempt=0",
        *settings,
    ):
        cmd.extend(["--set", setting])
    docs = yaml.safe_load_all(subprocess.check_output(cmd))
    return {
        doc["metadata"]["name"].split("-")[-1]: init
        for doc in docs
        if doc and doc["kind"] in ("Deployment", "Rollout")
        for init in doc["spec"]["template"]["spec"].get("initContainers", [])
        if init["name"] == "check-redis"
    }


class RedisInitTest(unittest.TestCase):
    """Verify Redis connection options and startup decisions."""

    def test_default_plaintext(self):
        """Plaintext installations start without TLS or a password."""
        checks = render()
        self.assertEqual(set(checks), {"server", "producer", "consumer", "drainer"})
        for check in checks.values():
            self.assertNotIn("--tls", check["args"][0])
            self.assertNotIn("REDISCLI_AUTH", str(check["env"]))

    def test_tls_without_auth(self):
        """During the TLS rollout all four checks can connect before AUTH."""
        checks = render(
            "redis.enabled=false",
            "externalRedis.enabled=true",
            "externalRedis.host=cache.example.org",
            "server.configs.redis.tls_enabled=true",
            "drainer.configs.redis.tls_enabled=true",
        )
        self.assertEqual(set(checks), {"server", "producer", "consumer", "drainer"})
        for check in checks.values():
            self.assertIn('--tls --sni "$REDIS_HOST"', check["args"][0])
            self.assertNotIn("REDISCLI_AUTH", str(check["env"]))

    def test_external_redis(self):
        """Use the configured endpoint and each workload's password Secret."""
        checks = render(
            "redis.enabled=false",
            "externalRedis.enabled=true",
            "externalRedis.host=cache.example.org",
            "externalRedis.port=6380",
            "server.configs.redis.tls_enabled=true",
            "server.configs.redis.primary_password._secretRef.name=cache",
            "server.configs.redis.primary_password._secretRef.key=token",
            "drainer.configs.redis.tls_enabled=true",
            "drainer.configs.redis.primary_password._secretRef.name=drainer-cache",
            "drainer.configs.redis.primary_password._secretRef.key=token",
        )
        self.assertEqual(set(checks), {"server", "producer", "consumer", "drainer"})
        for component, check in checks.items():
            env = {item["name"]: item for item in check["env"]}
            self.assertEqual(env["REDIS_HOST"]["value"], "cache.example.org")
            self.assertEqual(env["REDIS_PORT"]["value"], "6380")
            self.assertIn("--tls", check["args"][0])
            secret = "drainer-cache" if component == "drainer" else "cache"
            self.assertEqual(
                env["REDISCLI_AUTH"]["valueFrom"]["secretKeyRef"],
                {"name": secret, "key": "token"},
            )

    def test_bundled_redis_auth(self):
        """Use the bundled Redis chart's Secret when authentication is enabled."""
        checks = render(
            "redis.auth.enabled=true",
            "redis.auth.existingSecret=cache",
            "redis.auth.existingSecretPasswordKey=redis-password",
        )
        for check in checks.values():
            auth = next(e for e in check["env"] if e["name"] == "REDISCLI_AUTH")
            self.assertEqual(
                auth["valueFrom"]["secretKeyRef"],
                {"name": "cache", "key": "redis-password"},
            )

    def test_chart_generated_secret(self):
        """Keep the generated password out of the init container manifest."""
        checks = render(
            "server.configs.redis.primary_password._secret=dummy-test-value"
        )
        for component in ("server", "producer", "consumer"):
            check = checks[component]
            self.assertNotIn("dummy-test-value", str(check))
            auth = next(e for e in check["env"] if e["name"] == "REDISCLI_AUTH")
            self.assertEqual(
                auth["valueFrom"]["secretKeyRef"],
                {
                    "name": "check-hyperswitch-secrets",
                    "key": "ROUTER__REDIS__PRIMARY_PASSWORD",
                },
            )
        self.assertNotIn("REDISCLI_AUTH", str(checks["drainer"]["env"]))

    def test_only_pong_is_ready(self):
        """Reject server errors even when redis-cli exits successfully."""
        check = render("server.configs.redis.tls_enabled=true")["server"]
        with tempfile.TemporaryDirectory() as directory:
            cli = Path(directory, "redis-cli")
            cli.write_text(
                '#!/bin/sh\nprintf "%s\\n" "$REPLY"\nexit "$STATUS"\n', encoding="utf-8"
            )
            cli.chmod(0o700)
            for reply, status, ready in [
                ("PONG", 0, True),
                ("PONG", 1, False),
                ("NOAUTH", 0, False),
                ("AUTH failed: WRONGPASS\nPONG", 0, False),
                ("", 1, False),
            ]:
                with self.subTest(reply=reply, status=status):
                    result = subprocess.run(
                        check["command"] + check["args"],
                        capture_output=True,
                        timeout=5,
                        check=False,
                        env={
                            "PATH": directory + os.pathsep + os.defpath,
                            "REPLY": reply,
                            "STATUS": str(status),
                        },
                    )
                    self.assertEqual(result.returncode == 0, ready)


if __name__ == "__main__":
    unittest.main()
