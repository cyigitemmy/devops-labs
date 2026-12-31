# Review of my platform

## Surprise: the page hangs
The page did not open, and it gave no error either: it only waited. PageDown came after about a minute. All pods were green. In the database, pg_stat_activity showed one session that held a lock on the table payments and slept, and all others waited for it. I ended it with pg_terminate_backend. Next time: a limit for sessions that hold a lock and do nothing, set in the database itself.

## Surprise: a node is gone
The page did not open, and kubectl get nodes showed one node as NotReady. The database was on this node, and its disk, too, so it could not move. I started the node again, and everything came back by itself. Next time: an alert for nodes, and a word in the decision about the one database, because now we know what it costs.

## Surprise: a wrong name in Git
The users noticed nothing. Argo CD showed the application web as Progressing and then Degraded, since the new pods never became ready, and the old ones went on working. git log showed the commit of a colleague. I took it back with git revert. Next time: requests in the repository fees-prod need a second pair of eyes, and a test that renders the chart.

## Surprise: the table is gone
Every payment failed at once, and BudgetBurning came with the first mail. The log of the API said that the relation payments does not exist. I stopped nothing and restored the newest backup in under a minute. No payment was lost, by luck, since the backup was only seconds old. Next time: the program gets a database user that may not drop tables.

## Surprise: a wrong password
The API crashed again and again after a restart, and its log said that the password was wrong. The Secret in the cluster was different from the one in the folder with the keys. I wrote it again and restarted the pods. Next time: an operator fetches the Secret from a vault, and corrects it as Argo CD corrects everything else.

## Surprise: no new pods
The page opened, but there was one pod missing, and Argo CD was not content. The events of the ReplicaSet said that a quota with the name housekeeping forbids new pods. It was not in Git. I deleted it. Next time: a rule at the door of the cluster, so that quotas in this namespace can only come from Git.
