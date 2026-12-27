# GitHub Stars

The star count of a public GitHub repository, from the
[GitHub REST API](https://docs.github.com/en/rest/repos/repos#get-a-repository). No account or
API key. It shows how to combine `opendock.fetch` with `opendock.storage`: the last count is
saved, so it stays on the tile when a request fails and after OpenDock restarts.

GitHub allows 60 requests an hour from one address without an account, so the widget asks at
most once every 15 minutes for each repository, however often the dock is shown. A repository
that doesn't exist (or is private) says so in the tile.

To try it, choose Settings > Widgets > **Add Scripted Widget…** in OpenDock and pick this
folder, or copy it by hand:

```sh
mkdir -p ~/Library/Application\ Support/com.newyorkcompute.opendock/Widgets
cp -R Examples/Widgets/github-stars ~/Library/Application\ Support/com.newyorkcompute.opendock/Widgets/
```

Then choose Settings > Widgets > Scripted Widget > Add to Dock, select the new tile in Dock
Items, pick **GitHub Stars** under Widget, and type a repository as `owner/name`.

See [docs/scripted-widgets.md](../../../docs/scripted-widgets.md).
