// GitHub Stars: a repository's star count, from GitHub's public API. No account or API key.
// It shows how to keep the last good answer in opendock.storage and draw it when a request
// fails. docs/scripted-widgets.md explains update(), opendock.fetch and opendock.storage.

async function update({ settings, now }) {
  const repository = settings.repository.trim();
  if (!/^[\w-]+\/[\w.-]+$/.test(repository)) {
    return { repository, problem: "Use owner/name" };
  }

  // Each repository has its own key, because every tile of this widget shares the storage.
  // GitHub ignores case in names, and a storage key can be 128 characters at most.
  const key = repository.toLowerCase().slice(0, 128);
  const saved = opendock.storage.get(key) || {};

  // The dock also calls update() each time it comes back on screen, so an answer that is
  // still fresh is used again. GitHub allows 60 requests an hour without an account.
  const age = now - saved.askedAt;
  if (age >= 0 && age < settings.refreshMinutes * 60 * 1000) {
    return { repository, stars: saved.stars, problem: saved.problem };
  }

  let response;
  try {
    response = await opendock.fetch("https://api.github.com/repos/" + repository);
  } catch (error) {
    // Offline, most likely. Nothing reached GitHub, so the next update() may try again.
    opendock.log("request failed:", String(error));
    return { repository, stars: saved.stars, problem: "Can't reach GitHub" };
  }

  const answer = { askedAt: now };
  if (response.ok) {
    answer.stars = (await response.json()).stargazers_count;
  } else if (response.status === 404) {
    answer.problem = "Repository not found";
  } else {
    // Usually 403 or 429: too many requests. Keep the last count.
    opendock.log("GitHub returned", response.status);
    answer.stars = saved.stars;
    answer.problem = "GitHub returned " + response.status;
  }
  opendock.storage.set(key, answer);
  return { repository, stars: answer.stars, problem: answer.problem };
}

function render({ settings, data, locale }) {
  const repository = data ? data.repository : settings.repository;
  const refresh = settings.refreshMinutes * 60;

  // A count wins over a problem: a number from an hour ago says more than an error.
  if (data && typeof data.stars === "number") {
    const count = data.stars.toLocaleString(locale.replace(/_/g, "-").replace(/@.*/, ""));
    return {
      elements: [
        { type: "icon", symbol: "star.fill", color: "yellow" },
        { type: "number", value: data.stars, label: repository.split("/")[1] },
      ],
      refresh,
      accessibilityLabel: `${repository}, ${count} GitHub ${data.stars === 1 ? "star" : "stars"}`,
    };
  }

  const problem = (data && data.problem) || "Waiting for GitHub";
  return {
    elements: [
      { type: "icon", symbol: "star", color: "secondary" },
      {
        type: "column",
        children: [
          { type: "text", style: "primary", text: problem },
          { type: "text", style: "secondary", text: repository.slice(0, 100) || "No repository" },
        ],
      },
    ],
    refresh,
    accessibilityLabel: `GitHub stars for ${repository.slice(0, 100)}: ${problem}`,
  };
}
