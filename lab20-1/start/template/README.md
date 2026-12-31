# SERVICE_NAME

SERVICE_DESCRIPTION

- **Owner:** SERVICE_OWNER
- **Try it here:** `python3 app.py`, then open http://127.0.0.1:8080
- **Test it:** `python3 -m unittest`
- **Release it:** merge into `main`. Some minutes later, it is in production.
- **Is it well?** `kubectl get pods -n services -l app=SERVICE_NAME`
- **Go back:** `git revert`, and merge.
