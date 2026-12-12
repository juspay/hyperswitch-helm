"""Validate router Secret references with Helm and PyYAML.

Run after building chart dependencies, or use --parent-only to exercise the
router templates in a disposable copy without resolving child charts.
The default mode also checks whether the bundled chart provides the Secret.
"""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

import yaml


PASSWORD = "ROUTER__ANALYTICS__CLICKHOUSE__PRIMARY_PASSWORD"
BUNDLED = ("clickhouse", "admin-password")
EXTERNAL = ("external-analytics", "external-password")
MAIN = "main"
OLAP = "olap"


def render(helm, chart, flags):
    command = [helm, "template", "analytics-check", str(chart), "--namespace", "analytics-check"]
    for key, value in flags.items():
        command += ["--set", f"{key}={value}"]
    return list(yaml.safe_load_all(subprocess.check_output(command, text=True, timeout=90)))


def observe(documents):
    routers, probes, secrets = {}, set(), set()
    for doc in documents:
        if not doc:
            continue
        if doc["kind"] == "Secret":
            name = doc["metadata"]["name"]
            secrets.update((name, key) for field in ("data", "stringData") for key in doc.get(field, {}))
        if doc["kind"] not in {"Deployment", "Rollout", "Job"}:
            continue
        pod = doc["spec"]["template"]["spec"]
        name, kind = doc["metadata"]["name"], doc["kind"]
        if any(c["name"] == "check-clickhouse" for c in pod.get("initContainers", [])):
            probes.add((kind, name))
        for container in pod["containers"]:
            if kind == "Job" or container["name"] != "hyperswitch-router":
                continue
            envs = [e for e in container.get("env", []) if e["name"] == PASSWORD]
            refs = [e["valueFrom"]["secretKeyRef"] for e in envs]
            role = OLAP if "olap" in name else MAIN
            if role in routers or len(refs) > 1:
                raise AssertionError(f"duplicate router or password reference: {role}, {name}")
            routers[role] = (kind, (refs[0]["name"], refs[0]["key"]) if refs else None)
    return routers, probes, secrets


def verify(helm, chart, *, check_subcharts=True):
    cases = [
        ("default SQLx", False, None, None, False, {MAIN: None}),
        ("SQLx with bundled datastore", True, "sqlx", None, False, {MAIN: None}),
        ("bundled ClickHouse", True, "clickhouse", None, False, {MAIN: BUNDLED}),
        ("external ClickHouse", False, "clickhouse", None, False, {MAIN: EXTERNAL}),
        ("SQLx main + external ClickHouse OLAP", False, "sqlx", "clickhouse", False, {MAIN: None, OLAP: EXTERNAL}),
        ("bundled ClickHouse main + SQLx OLAP", True, "clickhouse", "sqlx", False, {MAIN: BUNDLED, OLAP: None}),
        ("SQLx Argo Rollout", False, "sqlx", None, True, {MAIN: None}),
        ("external ClickHouse Argo Rollout", False, "clickhouse", None, True, {MAIN: EXTERNAL}),
    ]
    failures = []
    for label, bundled, source, olap, rollout, expected in cases:
        flags = {"clickhouse.enabled": str(bundled).lower(),
                 "argoRollouts.enabled": str(rollout).lower()}
        if rollout:
            # Render the Argo workload without requiring mesh or metrics configuration.
            flags["argoRollouts.canary.trafficRouting.istio.enabled"] = "false"
            flags["argoRollouts.canary.analysis.enabled"] = "false"
        if source is not None:
            flags["server.configs.analytics.source"] = source
        if olap is not None:
            flags.update({"olap.enabled": "true", "olap.configs.analytics.source": olap})
        if EXTERNAL in expected.values():
            prefix = "server.configs.analytics.clickhouse.primary_password._secretRef"
            flags.update({prefix + ".name": EXTERNAL[0], prefix + ".key": EXTERNAL[1]})
        routers, probes, secrets = observe(render(helm, chart, flags))
        expected_routers = {role: ("Rollout" if rollout else "Deployment", ref)
                            for role, ref in expected.items()}
        expected_probes = {("Job", "hypers-v1-clickhouse-init")} if bundled else set()
        bundled_key_present = BUNDLED in secrets
        secret_ok = not check_subcharts or (bundled_key_present == bundled and EXTERNAL not in secrets)
        passed = routers == expected_routers and probes == expected_probes and secret_ok
        print(f"{'PASS' if passed else 'FAIL'} {label}: {routers}; readiness={bool(probes)}"
              + (f"; bundled key={bundled_key_present}" if check_subcharts else ""))
        if not secret_ok:
            failures.append(f"{label}: expected bundled key={bundled} and no external fixture Secret")
        if not passed:
            failures.append(f"{label}: expected {expected_routers}; readiness={bool(expected_probes)}")
    if failures:
        raise SystemExit("\n".join(failures))
    print(f"{len(cases)} Helm manifest cases passed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    root = Path(__file__).resolve().parents[2]
    parser.add_argument("--chart", type=Path, default=root / "charts/hyperswitch-app")
    parser.add_argument("--helm", default="helm")
    parser.add_argument("--parent-only", action="store_true")
    args = parser.parse_args()
    if not args.parent_only:
        verify(args.helm, args.chart)
        return
    with tempfile.TemporaryDirectory(prefix="hyperswitch-analytics-") as temporary:
        chart = Path(temporary) / "chart"
        shutil.copytree(args.chart, chart, ignore=shutil.ignore_patterns("charts"))
        metadata = chart / "Chart.yaml"
        data = yaml.safe_load(metadata.read_text())
        data.pop("dependencies", None)
        metadata.write_text(yaml.safe_dump(data))
        verify(args.helm, chart, check_subcharts=False)


if __name__ == "__main__":
    main()
