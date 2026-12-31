# The platform of Ada

## For whom, and what for?
Three small teams of a school company use it. Each can order a new service with one command and have it in production some minutes later, tested, signed and limited, without asking anybody. The fees page of twelve schools runs on it, too, and it is the reason why the platform must be careful.

## The way of a change
A commit goes to Gitea. Jenkins looks for secrets and weak libraries, tests, builds, scans the image, and tries the whole program once. After the merge it pushes the image, signs it, and writes the new version into the repository fees-prod. Argo CD reads this repository and brings the change into the cluster. At the door, Kyverno asks for the signature. Each step can say no, and then nothing after it happens. Nobody outside holds a key to the cluster.

## What happens if … is away?
| Part | Then | How long until it is back? |
|---|---|---|
| One web pod or API pod | Nobody notices | Seconds, by itself |
| The queue | Payments are saved, receipts come later | Under a minute, by itself |
| The database | Nobody can pay | Minutes, by hand if the node is gone |
| Jenkins or Gitea | Production runs on, but there are no releases | Minutes, by hand |
| The whole machine | All stops | About twelve minutes, one command, and at most five minutes of payments are lost |

## Who may do what?
Teams write in their own repository. The robot may push images and write versions, and cannot reach the cluster. Argo CD may only read Git. The key for signatures is only in Jenkins. The password of the backups lies outside of the platform, and on paper in the office.

## What it does not do
Everything stands on one machine. A second machine for the store of the backups comes first, because it costs little and protects against the worst day. There are no separate environments for testing, and people log in with passwords and not with two factors.
