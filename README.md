[![Profile - GameSpice addon](https://raw.githubusercontent.com/gamespice-platform/profile/main/docs/banner.png)](https://moddingcommunity.com/a/110-gs-profile)

One YAML file per NPC, weapon or player class, instead of one big config.

Requires Godot 4.7+.

- `GSProfileSet` lists, loads and validates all profiles of one kind.
- `GSProfile` is one loaded profile.
- `GSProfileRuntime` applies live edits on a server, gated by permission.

Features: tiers (addon, game, user, server), `extends`, `extra:` values, folder profiles with child sets, environment and command-line overrides, and a headless validator (`tools/profile_check.gd`).

## What it does

| Feature | State |
| --- | --- |
| One YAML file per NPC, weapon or player class (`GSProfile`) | Works |
| List, load and validate a set (`GSProfileSet`) | Works |
| Tiers (addon, game, user, server), `extends` and `extra:` values | Works |
| Folder profiles with child sets | Works |
| Environment and command-line overrides | Works |
| Live edits on a server, gated by permission (`GSProfileRuntime`) | Works |
| Headless validator (`tools/profile_check.gd`) | Works |

## Install / Getting started

1. Copy `addons/gs_profile/` and GameSpice Core's `addons/gs_core/` into your project.
2. Enable them in *Project > Project Settings > Plugins*.

Only GameSpice Core is required. Config paths and file formats are GameSpice Core's:

| Tier | Path |
| --- | --- |
| Addon | `cfg/addon/<addon>/` |
| Game | `cfg/game/<game>/` |
| Server addon | `cfg/server/addon/<addon>/` |
| Server game | `cfg/server/game/<game>/` |

These classes used to live in GameSpice Core (before API level 22); their names did not change. Full reference: [docs/profiles.md](docs/profiles.md).

```bash
git clone https://github.com/gamespice-platform/profile
cp -r profile/addons/gs_profile your-project/addons/   # then enable the plugin; copy gs_core too
```

## Develop

Link gs-core (`ln -s ../../gs-core/addons/gs_core addons/gs_core`), import the project once, then run the scenes in `examples/`: `profile_selftest`, `profile_runtime_selftest`, `profile_check_selftest` and `user_tier_selftest`.

## Used by

### Zee's Games

Zee's Games is a collection of games I made on GameSpice, for demonstration and for fun. They show what the platform can do, and they run on live servers you can join. Anybody can create games on GameSpice, and each addon is its own repository and can be used separately from the games and from the rest of GameSpice.

All fourteen games vendor it:

- [Fatal Contact](https://zeesgames.com/fatal-contact)
- [Airdrift](https://zeesgames.com/airdrift)
- [Playlot](https://zeesgames.com/playlot)
- [Hungario](https://zeesgames.com/hungario)
- [Buses From Hell](https://zeesgames.com/buses-from-hell)
- [Smash Copter](https://zeesgames.com/smash-copter)
- [Zombie Zone](https://zeesgames.com/zombie-zone)
- [Hide n Seek](https://zeesgames.com/hide-n-seek)
- [Prop Hunt](https://zeesgames.com/prop-hunt)
- [Murder Mystery](https://zeesgames.com/murder-mystery)
- [Deathrun](https://zeesgames.com/deathrun)
- [Wipeout](https://zeesgames.com/wipeout)
- [Dangerous Delivery](https://zeesgames.com/dangerous-delivery)
- [Look At Me](https://zeesgames.com/look-at-me)

The whole collection is at [zeesgames.com](https://zeesgames.com).

## Documentation

- [`docs/profiles.md`](docs/profiles.md): GSProfileSet/GSProfile: per-entity yml profiles, tiers, extends, folders, the user tier, the validator, adopters.

## Status

GameSpice is still a big work in progress and in active development. A lot of it works, but it is not ready yet.

GameSpice and the games built on it are now over 1.5 million lines of code as a whole. There is a lot to it, and that is a big part of why things take time. It is developed by one person right now, [gamemann](https://github.com/gamemann).

Expect rough edges and breaking changes. No dates are promised. Report problems on the [issue tracker](https://github.com/gamespice-platform/profile/issues).

## Licence

MIT licence, see [LICENSE](LICENSE). The only closed part of the [**GameSpice**](https://gamespice.net) platform is the web back end; you can use your own instead of GameSpice's.
