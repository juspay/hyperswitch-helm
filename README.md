<p align="center">
  <img src="https://raw.githubusercontent.com/juspay/hyperswitch/refs/heads/main/docs/imgs/hyperswitch-logo-dark.svg#gh-dark-mode-only" alt="Hyperswitch-Logo" width="40%" />
  <img src="https://raw.githubusercontent.com/juspay/hyperswitch/refs/heads/main/docs/imgs/hyperswitch-logo-light.svg#gh-light-mode-only" alt="Hyperswitch-Logo" width="40%" />
</p>

<h1 align="center">The open-source payments switch</h1>

<div align="center" >
The single API to access payment ecosystems across 130+ countries</div>

<p align="center">
  <a href="./charts/hyperswitch-stack/README.md#try-a-payment">Try a Payment</a> •
  <a href="./charts/hyperswitch-stack/README.md">Setup in k8s</a> •
  <a href="https://api-reference.hyperswitch.io/introduction"> API Docs </a> 
   <br>
  <a href="./charts/hyperswitch-stack/README.md#community-contributions">Community and Contributions</a> •
  <a href="./charts/hyperswitch-stack/README.md#copyright-and-license">Copyright and License</a>
</p>

<p align="center">
  <a href="https://github.com/juspay/hyperswitch/blob/main/LICENSE">
    <img src="https://img.shields.io/github/license/juspay/hyperswitch" />
  </a>
</p>
<p align="center">
  <a href="https://www.linkedin.com/company/hyperswitch/">
    <img src="https://img.shields.io/badge/follow-hyperswitch-blue?logo=linkedin&labelColor=grey"/>
  </a>
  <a href="https://x.com/hyperswitchio">
    <img src="https://img.shields.io/badge/follow-%40hyperswitchio-white?logo=x&labelColor=grey"/>
  </a>
  <a href="https://join.slack.com/t/hyperswitch-io/shared_invite/zt-2jqxmpsbm-WXUENx022HjNEy~Ark7Orw">
    <img src="https://img.shields.io/badge/chat-on_slack-blue?logo=slack&labelColor=grey&color=%233f0e40"/>
  </a>
</p>

<hr>

Hyperswitch is a community-led, open payments switch designed to empower digital businesses by providing fast, reliable, and affordable access to the best payments infrastructure.

Jump in and contribute to these repositories to help improve and expand Hyperswitch!

<img src="https://raw.githubusercontent.com/juspay/hyperswitch/refs/heads/main/docs/imgs/switch.png" />

## Usage

[Helm](https://helm.sh) must be installed to use the charts.
Please refer to Helm's [documentation](https://helm.sh/docs/) to get started.

Once Helm is set up properly, add the repo as follows:

```console
helm repo add hyperswitch https://juspay.github.io/hyperswitch-helm
```

You can then run `helm search repo hyperswitch-stack` to see the charts.

<b> Chart documentation is available in [Hyperswitch Stack directory](https://github.com/juspay/hyperswitch-helm/blob/main/charts/hyperswitch-stack/README.md). </b>

### Sandbox URLs and verification email

The sandbox defaults use `http://localhost:8080` for the router and `http://localhost:9050` for the Web SDK. These URLs are used by the Control Center in your browser. For local testing, use the port-forward commands in the Helm install notes and open the Control Center at `http://localhost:9000`.

For an ingress-based deployment, copy the [stack values file](charts/hyperswitch-stack/values.yaml) and update the `services.router.host` and `services.sdk.host` anchors to the router and Web SDK URLs reachable from your browser. Services such as PostgreSQL and SMTP that are called from inside the cluster can use Kubernetes Service DNS names.

The default sandbox sends verification messages to MailHog. If you are using the bundled SMTP settings, forward the service port and open the MailHog inbox at `http://localhost:8025`. Replace `hyperswitch` with your release namespace if it differs.

```sh
kubectl -n hyperswitch port-forward service/mailhog 8025:8025
```
