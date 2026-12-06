# Third-party notice

This repository documents the installation of third-party software. Nothing below is claimed as
our own.

## Hermes Agent

Property of **Nous Research**. Its code and license are at
<https://github.com/NousResearch/hermes-agent>. This repository only documents how to compile and
install it on Haiku; it does not redistribute its code.

## Haiku OS

A free operating system under the MIT license, maintained by **Haiku, Inc.** and its community:
<https://www.haiku-os.org/>.

## psutil patchset

The patches that make `psutil` build on Haiku belong to the **HaikuPorts** project:

- Repository: <https://github.com/haikuports/haikuports>
- Path: `dev-python/psutil/patches/psutil-6.0.0.patchset`
- Original preliminary port author: **François Revol** (*"WIP: preliminary Haiku port"*)

This repository **does not include** the patchset: it downloads it from HaikuPorts and keeps its
original license.

## Python packages

Every installed package (`pydantic`, `psutil`, `cryptography`, `openai`, and so on) keeps its own
project license. This repository does not redistribute them: it only lists versions and commands.

## Trademarks

ThinkPad, Haiku, Python, Rust and any other marks mentioned belong to their respective owners.
They are named for descriptive and technical purposes.
