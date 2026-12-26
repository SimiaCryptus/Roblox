Absolutely. If you're using **Google Antigravity as your primary coding environment**, I'd build a fairly lean Roblox toolchain around it.

The goal is to let Antigravity generate, build, test, and eventually publish games, with Roblox Studio primarily serving as the visual debugger and playtesting environment.

## **1\. Essential Windows setup**

I'd install these first, in roughly this order.

| Tool | Purpose | Priority |
| ----- | ----- | ----- |
| [Roblox Studio](https://create.roblox.com/) | Engine, visual editing, playtesting | Required |
| [Antigravity](https://antigravity.google/) | Agentic coding environment | Required |
| [https\://git-scm.com/](https://git-scm.com/) | Version control | Required |
| [https\://github.com/rojo-rbx/rokit](https://github.com/rojo-rbx/rokit) | Roblox toolchain manager | Required |
| [Rojo](https://rojo.space/) | File-based game development | Required |
| [https\://github.com/JohnnyMorganz/luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) | Luau language intelligence | Recommended |
| [https\://github.com/Kampfkarren/selene](https://github.com/Kampfkarren/selene) | Static analysis | Recommended |
| [https\://github.com/JohnnyMorganz/StyLua](https://github.com/JohnnyMorganz/StyLua) | Code formatting | Recommended |
| [https\://github.com/UpliftGames/wally](https://github.com/UpliftGames/wally) | Dependency management | Optional initially |
| [https\://github.com/lune-org/lune](https://github.com/lune-org/lune) | Standalone Luau execution | Recommended |

Roblox documents Rojo, Rokit, and Wally as part of its external development ecosystem. [\[create.roblox.com\]](https://create.roblox.com/docs/projects/external-tools)

**Use Rokit to install and pin the Roblox command-line tools**, rather than manually installing every binary.

This gives Antigravity a reproducible environment.

## **2\. Configure Antigravity**

Antigravity supports MCP servers, plugins, persistent rules, and agent workflows. [\[antigravity.google\]](https://antigravity.google/docs/mcp/?app=antigravity-ide-), [\[antigravity.google\]](https://antigravity.google/docs/plugins/)

I'd start with three things.

### **A. Luau language support**

Install a Luau language-server extension if compatible with your Antigravity editor.

This helps with:

* Roblox API completion  
* Type checking  
* Navigation  
* Catching invalid API usage

The external Luau tooling ecosystem is reasonably mature now. [\[oflight.co.jp\]](https://www.oflight.co.jp/en/columns/luau-developer-toolchain-rojo-selene-wally-2026)

### **B. Project-level agent instructions**

I'd give Antigravity a repository instruction file establishing rules like:

![][image1]

The exact instruction-file location should follow the Antigravity version you're using.

### **C. Git checkpoints**

Have the agent commit after verified milestones.

For agentic game development, this is particularly valuable because an agent might make a change that compiles successfully but completely ruins gameplay.

---

## **3\. The really interesting addition: Automated Roblox engine testing**

Here's something worth highlighting.

**Roblox now provides headless Luau execution through Open Cloud.**

This is much more useful for agentic development than simply running Luau locally.

The API can:

* Launch a Roblox server.  
* Load an actual game place.  
* Execute Luau against the Roblox engine.  
* Return execution results.  
* Return logs.  
* Run automated tests.

Roblox documents execution limits of five minutes per task and ten concurrent tasks per place. [\[create.roblox.com\]](https://create.roblox.com/docs/en-us/cloud/reference/features/luau-execution.md)

Documentation: [Roblox Open Cloud Luau Execution](https://create.roblox.com/docs/cloud/reference/features/luau-execution)

There's also an [https\://github.com/Roblox/place-ci-cd-demo](https://github.com/Roblox/place-ci-cd-demo).

**I would prioritize this integration over installing a bunch of extra editor extensions.**

It provides the missing feedback loop for autonomous agents.

One important distinction: headless engine tests are not a replacement for visual gameplay testing.

---

## **4\. My proposed Antigravity workflow**

I'd establish these commands as the agent's normal development interface:

| Command | Action |
| ----- | ----- |
| `rojo build` | Build the Roblox place |
| `stylua --check src` | Check formatting |
| `selene src` | Static analysis |
| `wally install` | Install dependencies |
| `rojo serve` | Synchronize with Studio |
| Custom test command | Execute automated tests |
| Custom publish command | Publish after approval |

Rather than giving Antigravity a giant collection of specialized tools, I'd create a small number of repository scripts.

For example:

my-roblox-game/  
├── src/  
│   ├── client/  
│   ├── server/  
│   └── shared/  
├── tests/  
├── scripts/  
│   ├── build.ps1  
│   ├── check.ps1  
│   ├── test.ps1  
│   └── publish.ps1  
├── default.project.json  
├── rokit.toml  
├── wally.toml  
└── README.md

The scripts become stable interfaces that the agent can invoke.

That also makes it straightforward to move the actual coding to Linux later.

---

## **5\. What I wouldn't install yet**

I'd avoid adding these until you actually need them:

* Large Roblox gameplay frameworks  
* Specialized state-management libraries  
* Complex dependency-injection frameworks  
* Multiple competing Roblox synchronization plugins  
* Large collections of unverified Roblox MCP servers

For small experimental games, those can create more problems than they solve.

Start with vanilla typed Luau, Rojo, and a clean module structure.

You can add dependencies when a concrete game requires them.

---

## **6\. One thing I'd investigate next: Roblox MCP**

Since Antigravity supports custom MCP servers, you could expose operations such as:

* Build game  
* Execute tests  
* Inspect Roblox instance hierarchy  
* Retrieve runtime errors  
* Run a Studio playtest  
* Capture screenshots  
* Publish a test version

Antigravity can connect to local or remote MCP tools. [\[antigravity.google\]](https://antigravity.google/docs/mcp/?app=antigravity-ide-)

Not all those operations are available out of the box, but the interface is a good fit.

### **My actual recommendation**

**Start with Antigravity \+ Roblox Studio \+ Rokit \+ Rojo \+ Luau LSP \+ Selene \+ StyLua \+ Lune.**

Then add Open Cloud engine testing.

That gives you a solid development pipeline without unnecessary infrastructure.

And given your preference for small, independent projects, I'd make the Roblox tooling reusable across separate game repositories rather than building one giant game-development framework.

The biggest payoff will come from getting Antigravity to **verify its own gameplay changes**, not from giving it more ways to generate code.
