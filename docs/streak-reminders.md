# Streak reminders

The daily streak works by itself. The notification "your streak is waiting" needs four things
from the owner of the game, and stays off (no REMIND ME button, no requests) until step 4.

Roblox's rules: the game needs 100 visits, players must be 13 or older and say yes to
notifications, and each gets at most one a day from a game. Roblox shows the question at most
once a month per player. Never pay for a yes or hold anything back over a no.
See https://create.roblox.com/docs/production/promotion/experience-notifications

1. **Text.** Creator Dashboard > the game > Engagement > Notifications > Create a Notification
   String. For example: `Day {day} of your streak is waiting. One ride gets you {shards} shards!`
   (99 characters at most; `{day}` and `{shards}` are filled in.) Copy its asset ID from the
   Actions menu.
2. **Key.** Creator Dashboard > Open Cloud > API Keys: make one with
   `user.user-notification:write`. Never put the key in the code or in a chat.
3. **Secret.** In the game's settings on the dashboard, add the key to the secrets store under
   the name `REMINDER_KEY`, with domain `apis.roblox.com`. In Studio, turn on Game Settings >
   Security > Allow HTTP Requests.
4. **Switch it on.** Put the asset ID from step 1 in `Config.Reminder.messageId`
   (`src/shared/Config.luau`) and publish.

If something is wrong with the key, each server says so once in its log
(`[StreakReminder] ...`). A 403 there can also just be a player who doesn't take notifications.
Studio never sends any.
