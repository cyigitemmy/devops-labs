"""Talks to the Server Register."""
import logging
import time

import requests

log = logging.getLogger(__name__)
TEMPORARY = {429, 502, 503, 504}


class RegisterError(Exception):
    """The register could not give an answer."""


class RegisterClient:
    def __init__(self, url, token, timeout=5, attempts=3):
        self.url = url.rstrip("/")
        self.timeout = timeout
        self.attempts = attempts
        self.session = requests.Session()
        self.session.headers["Authorization"] = f"Bearer {token}"

    def get(self, path, **parameters):
        """Ask once, and again if the problem may be temporary."""
        for attempt in range(1, self.attempts + 1):
            wait = 2 ** (attempt - 1)
            try:
                answer = self.session.get(
                    self.url + path, params=parameters, timeout=self.timeout)
            except (requests.ConnectionError, requests.Timeout) as error:
                problem = type(error).__name__
            else:
                if answer.ok:
                    return answer.json()
                problem = f"status {answer.status_code}"
                if answer.status_code not in TEMPORARY:
                    raise RegisterError(f"{path}: {problem}")
                hint = answer.headers.get("Retry-After", "")
                if hint.isdecimal():
                    wait = min(int(hint), 30)
            log.warning("%s: %s (attempt %d of %d)",
                        path, problem, attempt, self.attempts)
            if attempt < self.attempts:
                time.sleep(wait)
        raise RegisterError(f"{path}: gave up after {self.attempts} attempts")

    def servers(self):
        """Return the register's code, its date, and all servers."""
        page, found = 1, []
        while page is not None:
            answer = self.get("/v1/servers", page=page)
            found.extend(answer["servers"])
            page = answer["next_page"]
        log.info("received %d servers", len(found))
        return answer["register"], answer["date"], found
