# From dev to a release

| Branch | What a push does |
| --- | --- |
| `dev` | Builds and tests whichever app changed. Installers are on the run's page, under *Artifacts*. |
| `staging` | Tests and builds both apps, then publishes a **test version** tagged like `v1.3.0-staging.12`. The newest five are kept. |
| `main` | Tests and builds both apps, then publishes the **real release**, tagged `v1.3.0`. |

Nothing is published unless every test passes on Mac and Windows. The website and the
apps' update notices only ever offer real releases. Someone using a test version is told
when the real one is out.

## Try it on staging

```bash
git switch staging && git merge --ff-only dev && git push && git switch dev
```

Download it from the [Releases page](https://github.com/Adedejiosvaldo/vmixworship/releases),
marked *Pre-release*.

## Release it

Open a pull request from `staging` to `main` and merge it with **Create a merge commit**.
**Every church is offered the new version within a day**, so try the staging one first.

Then put the next number in `VERSION` on `dev`. Staging refuses a number that has
already been released, and `main` publishes nothing until the number is new.

## If staging and main have drifted apart

After a release, `main` has a merge commit that `dev` doesn't. Bring it back with
`git switch dev && git merge origin/main`.
