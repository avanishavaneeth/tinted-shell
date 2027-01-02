#!/usr/bin/env python3
"""Daily activity for the chart widget, as JSON: {"source": ..., "days": {"YYYY-MM-DD": 0..4}}.

Uses the public GitHub chart if a username is set (git config --global github.user NAME),
otherwise counts your own commits in local repositories.
"""
import json, re, subprocess, urllib.request
from collections import Counter

from gitstatus import repos


def git(*args):
    try:
        return subprocess.run(["git", *args], capture_output=True, text=True, timeout=15).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def from_github(user):
    req = urllib.request.Request("https://github.com/users/{}/contributions".format(user),
                                 headers={"User-Agent": "tinted-shell", "X-Requested-With": "XMLHttpRequest"})
    with urllib.request.urlopen(req, timeout=10) as r:
        page = r.read().decode("utf-8", "replace")
    days = {}
    for tag in re.findall(r"<[^>]*data-date=[^>]*>", page):
        date, level = re.search(r'data-date="([\d-]+)"', tag), re.search(r'data-level="(\d)"', tag)
        if date and level:
            days[date[1]] = int(level[1])
    return days


def open_issues(user):
    url = "https://api.github.com/search/issues?q=is:issue+is:open+user:{}&per_page=10".format(user)
    req = urllib.request.Request(url, headers={"User-Agent": "tinted-shell"})
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            data = json.load(r)
        return {"count": data["total_count"], "items": [
            {"title": i["title"], "url": i["html_url"], "repo": i["repository_url"].rsplit("/", 1)[-1]}
            for i in data["items"]]}
    except (OSError, ValueError, KeyError):
        return None


def from_local():
    count = Counter()
    for repo in repos():
        email = git("-C", str(repo), "config", "user.email")
        if email:
            count.update(git("-C", str(repo), "log", "--all", "--since=1 year ago", "--fixed-strings",
                             "--author=" + email, "--date=short", "--format=%ad").split())
    return {d: min(4, 1 + n // 3) for d, n in count.items()}


def main():
    user = git("config", "--global", "github.user")
    valid = bool(re.fullmatch(r"[A-Za-z0-9-]{1,39}", user))
    extra = {"user": user if valid else "", "issues": open_issues(user) if valid else None}
    if valid:
        try:
            days = from_github(user)
            if days:
                print(json.dumps({"source": "GitHub", "days": days, **extra}))
                return
        except OSError:
            pass
    print(json.dumps({"source": "Local commits", "days": from_local(), **extra}))


if __name__ == "__main__":
    main()
