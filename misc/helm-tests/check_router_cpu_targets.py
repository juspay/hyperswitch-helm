"""Run from the repository root with Helm, resolved chart dependencies and PyYAML."""

import subprocess

import yaml


def cpu_target(template, overrides):
    command = [
        "helm", "template", "synthetic", "charts/hyperswitch-app",
        "--show-only", f"templates/router/{template}.yaml",
    ]
    for override in overrides:
        command.extend(["--set", override])
    output = subprocess.check_output(command, text=True)
    hpa, = (
        doc for doc in yaml.safe_load_all(output)
        if doc and doc["kind"] == "HorizontalPodAutoscaler"
    )
    target, = (
        metric["resource"]["target"] for metric in hpa["spec"]["metrics"]
        if metric["type"] == "Resource" and metric["resource"]["name"] == "cpu"
    )
    return target["averageUtilization"]


if __name__ == "__main__":
    primary = ["autoscaling.targetCPUUtilizationPercentage=53"]
    olap = primary + [
        "olap.enabled=true", "olap.autoscaling.enabled=true",
        "olap.autoscaling.targetCPUUtilizationPercentage=67",
    ]
    for label, template, overrides, expected in [
        ("primary default", "hpa", [], 70),
        ("primary with override 53", "hpa", primary, 70),
        ("OLAP with override 67", "olap", olap, 67),
    ]:
        actual = cpu_target(template, overrides)
        print(f"{label}: expected {expected}, rendered {actual}")
        if actual != expected:
            raise SystemExit(1)
