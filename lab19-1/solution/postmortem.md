# Incident of 12 January: at the first bell, one payment in ten failed

## Impact
For one minute, ten of 100 payments failed. The families saw "payment service problem" and had to press the button again. The budget of the whole month was used up, several times over.

## Timeline
08:00 The first bell. 08:00:20 Prometheus counts the first failed payments. 08:01 BudgetBurning fires, and the mail arrives. 08:02 The rush is over, and the errors stop by themselves. 08:15 The reason is found in the log of the API.

## Why did it happen?
Each payment opened a connection of its own to the database, which allows 100. Nobody had known of this limit, because we had never tested with more than a few families at the same time.

## What went well, and where were we lucky?
The alert came within a minute, and the log named the reason. We were lucky that the rush lasted only one minute. No payment was saved twice, and none was lost after it had been confirmed.

## What we change
| What | Who | Until when |
|---|---|---|
| A pool of connections in front of the database | Amina | 13 January |
| A test with 300 families before each term | Chidi | 1 February |
| An alert when 80 of 100 connections are in use | Bayo | 20 January |
