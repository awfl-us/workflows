# AWFL Workflows (Scala)

### Native ProjectManager/PostgreSQL checkpoint (November 16, 2026)

The unchanged Scala ProjectManager and its published compiled Rust release now run to completion in both a normal **production Firestore** session (59 effects, 56.82 s) and local real-database tests using a local AWFL Jobs server (**three PostgreSQL and three Firestore** main executions, 59 effects each). The local tests used a test-only CLI callback bridge and must **not** be treated as a matched production speed comparison. Median cumulative **native execution-store only** latency was ~314 ms on PostgreSQL versus ~2,811 ms on Firestore; individual Jobs Storage calls were **not** measured. Three detached Rust maintenance children still fail with a previously observed subtraction error.

**Next:** finish the server's [PostgreSQL production cutover and end-to-end latency investigation](https://github.com/awfl-us/server/blob/feat/jobs-document-storage-provider/docs/postgres-production-cutover-latency-handoff-2026-11-16.md), preserving Firebase Auth and validating ordinary session/event/callback paths. Production still uses Firestore; full PostgreSQL deployment, data backfill, and final latency attribution remain pending. The November 13 section below is retained as historical developer-loop guidance.

### Native ProjectManager development (November 13, 2026)

The native compiler/publisher is available through
[the one-command developer loop](docs/native-development-loop.md).
From this repository (with a sibling compiler-rust checkout), run:

    python3 scripts/native-dev.py codebase-ProjectManager --recursive
    python3 scripts/native-dev.py codebase-ProjectManager --recursive --publish

The first invocation only compiles and validates; the second activates
content-addressed native GCS releases using existing IAM. All 26 static ProjectManager dependency binaries compile. The published root and its
resolved dependencies have since run in local Jobs tests, and a normal production
Firestore ProjectManager session completed; end-to-end PostgreSQL **production**
execution and full release validation remain outstanding. The PostgreSQL production
storage provider is not switched on.


> Native Rust workflow releases: see [native publication and rollout notes](docs/native-rust-publication.md).
> Native compilation and effectful workflow support remain experimental;
> Google Workflows is the default production backend.

AWFL Workflows is a Scala 3 toolkit for building, generating, and deploying Google Cloud Workflows with the AWFL DSL. It includes a ready-to-deploy, tool-enabled chat EventHandler, common CLI/task tools, and reusable helpers to accelerate new workflow development.

## Features
- Tool-enabled chat router (EventHandler) with prompts, preloads, and task guidance
- Mixin-based agents: compose behavior with small traits (Prompts, Preloads, Tasks, Cli, Tools)
- CLI/tool runners: READ_FILE, UPDATE_FILE, RUN_COMMAND, lightweight task helpers
- Helpers: ToolDispatcher, ToolDefs resolution, context preloads, task utilities, queueing
- Example workflows for reference (builders, dispatchers, domain samples)
- YAML generation to yaml_gens/ for direct deployment to Google Cloud Workflows

## Agent composition via mixins (traits)
The core design uses Scala traits so you can compose agent behavior declaratively. The built-in Agent trait wires together the chat workflow, prompts, preloads, task guidance, and CLI tools using the DSL.

- Composition stack
  - Agent extends Workflow with EventHandler with Preloads with Tasks with Cli
  - Prompts are layered by traits (Prompts → Cli → Tasks → Preloads output)
  - Tools are aggregated similarly (Tools → Cli tools → Task tools)
- Output workflows
  - Every Agent produces two workflows automatically:
    - {AgentName}: tool-enabled chat handler
    - {AgentName}-prompts: returns the composed prompt list for inspection/testing

Minimal agent example

```scala
import us.awfl.workflows.traits.Agent

object HelloAgent extends Agent {
  override def preloads = List(
    // Inject file/command output as additional system context
    PreloadFile("AGENT.md"),
    PreloadCommand("date -u")
  )

  override def prompt =
    """You are a helpful assistant for the Hello project.
       Respond succinctly and use the preloaded docs as context.""".stripMargin
}
```

Customizing tools and prompts

You can refine the allowed toolset or prompts by overriding the trait builders. For example, restrict to read-only CLI access by overriding buildTools:

```scala
import us.awfl.workflows.traits.Agent
import us.awfl.dsl.*
import us.awfl.dsl.auto.given

object ReadOnlyAgent extends Agent {
  override def prompt = "Read-only assistant"

  // Keep only READ_FILE; drop UPDATE_FILE and RUN_COMMAND
  override def buildTools = joinSteps(
    "readOnlyTools",
    super.buildTools,
    buildList("limitCliTools", List("READ_FILE"))
  )
}
```

Prompts are composed similarly. The Cli trait injects a small system note about file view limits; the Tasks trait appends task-management guidance and current task context. You can add your own guidance, e.g.:

```scala
override def buildPrompts = joinSteps(
  "extraGuidance",
  super.buildPrompts,
  buildList("myGuidance", List(ChatMessage("system", str("Prefer small, incremental changes."))))
)
```

Under the hood, EventHandler resolves the agent for the session, determines the allowed tool names, and executes tool calls via helpers.ToolDispatcher. See AGENT.md for a deeper walkthrough of routing, locking, and post-processing.

## Repository layout
- build.sbt – Scala 3, sbt build
- src/main/scala/us/awfl/workflows
  - EventHandler.scala – tool-enabled chat router
  - helpers/ – ToolDispatcher, ToolDefs, Context, Tasks, Queue
  - tools/ – CLI and task tools
  - traits/ – Agent, Tools, Tasks, Preloads, Prompts, Cli, ToolWorkflow
  - codebase/ – ProjectManager, AWFL CLI examples, builder workflows, domain samples
- yaml_gens/ – generated workflow YAML

## Native Rust backend: experimental, no workflow migration yet

The current default deployment target is **Google Cloud Workflows YAML**.
`awfl-us/compiler-rust` can also compile compatible constructed Scala DSL
workflows to statically generated Rust ABI 3 / IPC protocol 2 executables.
The published DSL's step/CEL constructors are unchanged; only optional
`CelFunctions`/`CallOperations` name constants were added. **Do not rewrite
or bulk-migrate application workflows to native** while coverage and
rollback are being verified.

As of November 11, 2026, native compiler PRs #1–#7 and server execution PRs
#72/#78/#79 are merged. Real unchanged `LoadConversationHistory` and
`evals/Product` Scala source compiled and ran through generated Rust fixtures.
Only a *pure* `NativePilot` was exercised through tagged Cloud Run Jobs in
GCP; the regular native routing flag remains **disabled**. The separate
private GCS native-artifact publisher is described in the
[native publication/canary runbook](docs/native-rust-publication.md).
The canonical feature/compatibility inventory, remaining gates, and next
steps are in
[compiler-rust's verified roadmap](https://github.com/awfl-us/compiler-rust/blob/main/docs/current-state-and-roadmap.md).

Pending features include durable `Parallel`/`ParallelFor`, callbacks, child
workflows, provider-specific adapters, full CEL/error/retry parity, OS
sandboxing, public API end-to-end tests, and measured latency/throughput.
Google Workflows remains the required fallback for unsupported workflows;
production native routing must not be enabled based on pure-fixture tests.

## Prerequisites
- Java 17+
- sbt 1.11+
- gcloud CLI authenticated to your GCP project (for deployment)
- Optional but recommended: pipx to install the awfl CLI for watch-and-deploy

Before deploying, ensure the Workflows API is enabled and you are authenticated:

```bash
gcloud auth login
# Optionally also:
gcloud auth application-default login

gcloud config set project YOUR_PROJECT_ID
gcloud services enable workflows.googleapis.com
```

## Quickstart
1) Build

```bash
sbt clean compile
```

2) Generate YAML for one or more workflows (agents included)

This project uses the AWFL compiler to emit YAML. Pass fully qualified workflow class names to sbt run, for example:

```bash
sbt "run us.awfl.workflows.EventHandler"
sbt "run us.awfl.workflows.helpers.ToolDispatcher"
sbt "run us.awfl.workflows.codebase.ProjectManager"  # generates ProjectManager.yaml and ProjectManager-prompts.yaml
```

Outputs are written to yaml_gens/ (e.g., EventHandler.yaml, helpers-ToolDispatcher.yaml, ProjectManager.yaml, plus any companion -prompts workflows).

3) Inspect prompts (optional)

The -prompts workflow returns the fully composed prompt list (system prompt + CLI status + preloads + task guidance). After deployment, you can run it directly to review:

```bash
gcloud workflows run ProjectManager-prompts --location us-central1
```

4) Deploy manually with gcloud (example)

```bash
gcloud workflows deploy EventHandler \
  --source yaml_gens/EventHandler.yaml \
  --location us-central1

# To run
gcloud workflows run EventHandler --location us-central1
```

## Developer workflow with the awfl CLI (watch and auto-deploy)
The awfl CLI can watch your Scala sources, regenerate YAML on changes, and automatically deploy to Google Cloud Workflows.

- Install:

```bash
pipx install awfl
```

- Run the watcher from the project root:

```bash
awfl dev watch
```

What it does:
- Watches Scala sources for changes
- Invokes sbt to regenerate the relevant workflow YAML files under yaml_gens/
- Deploys updated workflows to Google Cloud Workflows

Requirements:
- gcloud must be installed, authenticated, and configured with your target project (and region as applicable)
- The Workflows API must be enabled

Stop the watcher with Ctrl+C.

## Using Agents, Prompts, and Preloads
Agents let you define a base system prompt and preloads that inject file/command output at workflow start. Each Agent automatically exposes two workflows:
- {AgentName}.yaml – the tool-enabled chat workflow
- {AgentName}-prompts.yaml – a companion workflow that returns the composed prompt list

See AGENT.md for detailed guidance and end-to-end examples, including the EventHandler flow, agent→tools resolution, locks/Exec lifecycle, and prompts/preloads/tasks composition.

## Tools overview
- CLI tools
  - READ_FILE { filepath }
  - UPDATE_FILE { filepath, content }
  - RUN_COMMAND { command }
- Task helpers
  - Create/update task records for long-running edits or batch work
- Tool dispatch
  - ToolDispatcher runs function tool calls and persists tool responses back into the conversation

## Notes for building workflows with the DSL
- Prefer Value[T] over raw String when constructing dynamic names/IDs; wrap CEL with str(...)
- EventHandler resolves the allowed tool set for an Agent and dispatches tool calls by exact function name

## Advanced documentation
- See AGENT.md for agent construction details and links to reference implementations (ProjectManager, CliManager)

## Publishing to Maven Central (sbt-ci-release)
This repository is configured to publish to Maven Central using sbt-ci-release and sbt-dynver.

Prerequisites (GitHub repository secrets):
- SONATYPE_USERNAME, SONATYPE_PASSWORD
- PGP_SECRET (ASCII-armored private key), PGP_PASSPHRASE

How to publish a release:
1) Create an annotated tag for the release commit, e.g.:

```bash
git tag -a v0.1.0 -m "v0.1.0"
git push origin v0.1.0
```

2) Create and publish a GitHub Release for that tag. The CI workflow will run on release publish and invoke:

```bash
sbt -no-colors -Dsbt.supershell=false ci-release
```

Versioning notes:
- Versions are derived from Git tags via sbt-dynver.
- The default expects tags prefixed with "v" (e.g., v0.1.0). If you prefer unprefixed tags, uncomment the dynverTagPrefix setting in build.sbt.

Other notes:
- Do not set publishTo or credentials in build.sbt; sbt-ci-release manages Sonatype credentials from CI environment variables.
- The POM metadata (organization/name, description, homepage, licenses, scmInfo, developers) is included for Maven Central requirements.
- Ensure your release does not depend on -SNAPSHOT artifacts; Maven Central rejects releases with snapshot dependencies.

## License
MIT (see LICENSE)

### Published native streaming capability

`scripts/native-dev.py` and `scripts/publish-native.sh` propagate
`stream_ipc_version:1` from compiled Rust manifests to IAM-published
`streamIpcVersion:1` release metadata. Older manifest versions omit
the field and retain the one-shot path in the server. This adds no
resource or IAM change. See the compiler-rust and server persistent
native IPC implementation plans dated November 13, 2026.

### Building with a pinned workflow-utils snapshot

While workflow-utils 0.3.8 propagates to Maven Central, `build.sbt` selects `0.3.8-ab6a50d-SNAPSHOT`, built locally from the exact tested `ab6a50dbc1582ee2cbfa32b062b2ebea5961d706` commit. `scripts/native-dev.py` installs this artifact via the existing `scripts/install-model-aware-workflow-utils.sh` on a cold Scala build and aligns the Rust compiler frontend dependency. For direct sbt builds, run `bash scripts/install-model-aware-workflow-utils.sh` first. Native main CI compiles the closure and requires the server streaming identity acceptance test before publication. Once Central serves the stable 0.3.8 artifact, restore the release pin and remove the temporary snapshot wiring where appropriate.
