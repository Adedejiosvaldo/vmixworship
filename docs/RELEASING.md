# From dev to a release

| Branch | What a push does |
| --- | --- |
| `dev` | Tests whichever app changed. |
| `staging` | Tests both apps, builds them, **installs and opens each one on a fresh machine**, then publishes a test version tagged like `v1.3.0-staging.12`. The newest five are kept. |
| `main` | Does the same for the real version, then **waits for approval**. Once approved, it publishes `v1.3.0` and updates the website. |

The website and the apps' update notices only ever offer real releases. Someone using a
test version is told when the real one is out.

## An installer from any branch

Actions → **Windows app** or **macOS app** → **Run workflow**, choose the branch, then
download it from *Artifacts* on the run's page.

## Try it on staging

```bash
git switch staging && git merge --ff-only dev && git push && git switch dev
```

Download it from the [Releases page](https://github.com/Adedejiosvaldo/vmixworship/releases),
marked *Pre-release*. `opened-mac` and `opened-windows`, on the run's page, are pictures of
the installed apps.

## Release it

1. Set the date in [CHANGELOG.md](../CHANGELOG.md) and send it through `staging`.
2. Open a pull request from `staging` to `main` and merge it. GitHub only allows it once
   `ready` has passed on `staging`.
3. When the **Release** run asks, choose **Review deployments** → **production** →
   **Approve and deploy**. Not on a Sunday morning.
4. Put the next number in `VERSION` on `dev`.

If the number in `VERSION` is already released, merging to `main` updates only the website.

## If a release is bad

Actions → **Roll back**: type the version to return to and the one to withdraw, then
approve. New downloads and the website go back at once. Churches that already have the bad
version keep it until a fixed one is out, so release that soon, with a new number.

## How it's set up

- **`production` environment:** needs a reviewer, and only `main` can use it.
- **`main` rules:** pull requests only, `ready` must pass, no force pushes.
- **`live` branch:** what the website shows. In Vercel, it's the Production Branch. Only the
  Release and Roll back workflows move it.
