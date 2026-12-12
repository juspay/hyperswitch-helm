"""Render the dashboard and web SDK, rejecting duplicate YAML mapping keys."""

import argparse
import pathlib
import subprocess
import tempfile

import yaml


class StrictLoader(yaml.SafeLoader):
    """Reject duplicate mapping keys instead of silently taking the last value."""

    def construct_mapping(self, node, deep=False):
        mapping = {}
        for key_node, value_node in node.value:
            key = self.construct_object(key_node, deep=deep)
            if key in mapping:
                raise ValueError(f"duplicate YAML key {key!r}, line {key_node.start_mark.line + 1}")
            mapping[key] = self.construct_object(value_node, deep=deep)
        return mapping


def check(helm, chart, scenario, labels, output=None):
    """Require strict YAML and preserve both selectors and extra pod labels."""
    with tempfile.NamedTemporaryFile(mode="w", suffix=".yaml") as values:
        yaml.safe_dump({"podLabels": labels}, values)
        values.flush()
        raw = subprocess.check_output(
            [helm, "template", "checkout", str(chart), "--values", values.name], text=True
        )
    if output is not None:
        (output / f"{chart.name}-{scenario}.yaml").write_text(raw)
    docs = list(yaml.load_all(raw, Loader=StrictLoader))
    deployment, = (
        doc for doc in docs if doc and doc.get("kind") == "Deployment"
        and doc["metadata"]["name"] == f"checkout-{chart.name}"
    )
    service, = (
        doc for doc in docs if doc and doc.get("kind") == "Service"
        and doc["metadata"]["name"] == deployment["metadata"]["name"]
    )
    spec = deployment["spec"]
    pod_labels = spec["template"]["metadata"]["labels"]
    match_labels = spec["selector"]["matchLabels"]
    service_labels = service["spec"]["selector"]
    assert match_labels, "deployment selector must not be empty"
    assert service_labels, "service selector must not be empty"
    assert match_labels.items() <= pod_labels.items(), "deployment selector changed"
    assert service_labels.items() <= pod_labels.items(), "service would lose its pod endpoints"
    for key, value in labels.items():
        assert pod_labels[key] == deployment["metadata"]["labels"].get(key, value), key
    return f"Release={pod_labels['app.kubernetes.io/instance']} · extra label={pod_labels.get('environment', '—')}"


def main():
    """Run baseline, custom-only and colliding-label cases for both charts."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=pathlib.Path, default=pathlib.Path.cwd())
    parser.add_argument("--helm", default="helm")
    parser.add_argument("--output", type=pathlib.Path)
    args = parser.parse_args()
    if args.output:
        args.output.mkdir(parents=True, exist_ok=True)
    failures = 0
    for name, identity in [
        ("hyperswitch-control-center", "app"),
        ("hyperswitch-web", "app.kubernetes.io/name"),
    ]:
        for scenario, labels in [
            ("defaults", {}),
            ("custom", {"environment": "staging"}),
            ("collision", {
                identity: "not-the-deployment",
                "app.kubernetes.io/instance": "not-the-release",
                "helm.sh/chart": "not-the-chart",
                "environment": "staging",
            }),
        ]:
            try:
                detail = check(args.helm, args.root / "charts" / name, scenario, labels, args.output)
            except (AssertionError, ValueError, yaml.YAMLError, subprocess.CalledProcessError) as error:
                failures += 1
                print(f"FAIL  {name} / {scenario}: {error}")
            else:
                print(f"PASS  {name} / {scenario}: {detail}")
    print(f"{6 - failures}/6 render checks passed")
    return int(failures > 0)


if __name__ == "__main__":
    raise SystemExit(main())
