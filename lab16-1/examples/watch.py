"""Asks a page, restarts its container if it stays silent, and tells people.

Usage: watch.py <address> <container>
"""
import subprocess
import sys
import time
import urllib.request


def healthy(address):
    try:
        with urllib.request.urlopen(address, timeout=5) as answer:
            return answer.status == 200
    except OSError:                      # refused, timeout, or an error page
        return False


def stays_silent(address, tries=3, pause=5):
    """One lost packet is no failure. Three silent answers are one."""
    for number in range(tries):
        if healthy(address):
            return False
        if number < tries - 1:
            time.sleep(pause)
    return True


def tell(text):
    print(text)          # in production: SNS, e-mail, or the chat of the team


def main(address, container):
    if not stays_silent(address):
        return 0
    tell(f"{address} is silent. I restart {container}, once.")
    subprocess.run(["docker", "restart", container], check=True)
    if stays_silent(address):
        tell(f"{address} is still silent. A person must look at it now.")
        return 2
    tell(f"{address} answers again. Please find out why it stopped.")
    return 1


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
