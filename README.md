# Fling Faster

Works out the tackle for every fish at Fish Flingers from your catches, the Ratings and hints, highlights the buttons to
click, and draws the way to the habitat to fish next.

Fling Faster is a helper for the Fish Flingers minigame. In each game every fish lives at one of the four habitats and
wants its own bait, hook and casting distance, and the only way to find them is to cast and see how well each catch
rates. The plugin keeps track of every catch, the Ratings interface and the hints you hear, works out which tackles each
fish could still want, and shows you what to try next, so you spend the game catching fish instead of guessing.

## The tackle to use

- The control panel's buttons you still need to click are outlined: the bait, the hook and the weights that add up to
  the distance, in the fewest clicks.
- Once the control panel holds the tackle and you stand in the habitat it is for, Cast is outlined until you cast.
- While a fish's tackle is unknown, each tackle suggested is the one expected to rule out the most of the tackles left,
  and only tackles that could still be the right one are suggested. Between about equally good ones the choice is random,
  so players who know the same try different tackles and find more by sharing.
- Once every fish at a habitat is found, its tackle is that of its heaviest fish. With Navigation on, the tackle shown
  is for the habitat to fish next, also while you still stand in another one.

## The table

- One row per fish: Fish, Habitat, Weight, Bait, Hook and Distance. A cell shows "?" while nothing is known, the one or
  two choices left, or how many are left ("3 left").
- Green marks what is certain: a fish's name once the game counts it caught at 100%, and a part once only one choice is
  left.
- Dimmer text marks a part that other players' hints have narrowed further than what is certain, until it is confirmed.
  No two fish share a bait, hook or distance, so a hint for one fish can narrow another's parts too.
- Click a row to go for that fish. Its row is outlined, the highlights show its tackle (the next one to try while it
  isn't found), and you are sent to its habitat unless you are there already. This lasts until you click the row again,
  the game ends or you hide the table. Clicking another row switches to that fish.
- While the game's interfaces are unlocked, hold Alt and drag the table to move it, or drag its edges or corners to
  resize it. The text takes the largest size that fits, so the whole table always shows. It keeps its place and size.
- The Hide the table setting hides it, and the highlights still guide you.

## The score

- During a game, the four rows of the game's score panel read Total fish, Total weight, Big fish and Assists, with big
  fish out of 3 and assists out of 6, the most that count in a game. The game's own rows show the heaviest fish, and
  the big fish only as a number in brackets.

## Where to fish

- While you are away from the habitat to fish next, "GO TO LAKE" (or the river, beach or docks) shows under the control
  panel, over the minigames button.
- With Navigation on, the habitat's outline is drawn on the ground, with a route from you to its nearest barrel.
  Both hide while you stand in the habitat. With Navigation off, the habitat to fish next is only named, and the tackle
  shown is for the habitat you are at.
- While tackles are still unknown, you stay at a habitat until its fish are found, then move on through the docks, lake,
  river and beach.
- With Intelligent routing on, you also stay after that until the habitat depletes a level, which saves the walk back.
  You move on sooner if that's needed to find the other fish by minute 9 of the 10, even in a slow game, or if the rest
  of the game is only enough for the habitats still to search and their fish are expected to be heavier. Once every
  tackle is found, the plugin picks the least depleted habitat, then the nearest.
- With it off, the plugin moves on as soon as a habitat's fish are found, and stops sending you anywhere once every
  tackle is found. The highlights then show the best tackle for the habitat you are at, and a row you click still leads
  you to its fish.

## Ratings

- "OPEN RATINGS" and a flashing outline on the Ratings button ask you to open the Ratings interface while the plugin
  doesn't know every fish's habitat. It reads them as you open it, so once a game is enough.
- You don't need Ratings for a fish's weight class. The last digit of a perfect catch's weight tells it.

## Hints

- The fisherman's hint is read from his dialogue, with full-screen dialogue on or off.
- In the waiting area, from 4:30 on the countdown, "GET HINT" in the minigame window reminds you to ask the fisherman.
  Once you have your hint it shows there under "Hint to share:" as shorthand to type in chat for others, such as "bass
  bw".
- With the chat permission, other players' hints are read from chat from 4:30 on the countdown. Shorthand works, such as
  "salmon dbl", "cod 1-2" or "trout g moth", and so do several hints for a fish, such as "herring docks worm bw 1-2".
  Private messages are not read.
- During the game only whole tackles are read, such as "herring worm wood 3". The fish can be left out if the habitat is
  named, by its first letter too: "docks/greenm wood,3" or "d1 greenm wood 3" is tried for a fish there that it fits.
- Hints from other players can be wrong, so they are checked against everything else known. A hint that contradicts what
  is certain is set aside. When hints contradict each other the latest is believed, as it may be a correction. What they
  narrow shows dimmer in the table until it is confirmed.

## Quick-cast indicator and big fish

- Quick-cast indicator: after a perfect catch with the tackle still highlighted, a green box on Cast shrinks to
  nothing over the tick in which you can cast again.
- Big fish guard: while a big fish is hooked, Cast is covered and clicks on it are blocked, so a stray click can't cast
  again and lose the fish. With or without the guard, the plugin asks for no other tackle or habitat until the fish is
  caught or gone.
- Big fish tile markers: the tile of each big fish another player has hooked within 32 tiles of you is filled in
  see-through green, so you can find it and help. The tiles stop showing at 6 assists, the most that count in a game,
  and hide while you have a big fish of your own hooked.
- After a big fish or an assist, Cast is outlined again if the habitat you are in is still the one to fish. After a
  big fish of your own it waits until the fish is reeled in, as casting sooner is interrupted.

## Getting started

1. Install Fling Faster and PrettyUI, which it needs.
2. Allow chat access when asked if you want other players' hints read from chat. Everything else works without it.
3. Go to Fish Flingers. The table opens in the waiting area when the countdown to the next game starts, and the
   highlights start with the game.
4. Change what it shows on its settings page.

## Settings

| Setting | Default | What it does |
|---|---|---|
| Quick-cast indicator | On | The shrinking box on Cast after a perfect catch with the tackle still highlighted. |
| Big fish guard | On | Covers Cast while a big fish is hooked. |
| Big fish tile markers | On | Fills the tiles of other players' big fish near you in green until you have 6 assists. |
| Hide the table | Off | Hides the table; the highlights still guide you. |
| Intelligent routing | On | Stays at each habitat until it depletes a level while there is time, then goes to the nearest of the least depleted; when off, finds all the tackles, then stops. |
| Navigation | On | Draws the way to the habitat to fish next; when off, it is only named. |

## Good to know

- The plugin only does anything at Fish Flingers. Elsewhere it only checks where you are when you log in or change area.
- Everything learned about a game is forgotten when it ends, and when you leave Fish Flingers, log out or change world.
- It never clicks, casts or types for you: every click and chat message is your own.
- While its messages show, it hides the game's minigames button under "GO TO" and "OPEN RATINGS", and in the waiting
  area the minigame window's line saying no minigame is active, under the hint. They show again once the message goes.
- During a game it hides the game's own score rows under its own, and shows them again after it.
- It changes none of your game settings, and no data is sent anywhere. Only the plugin's settings and
  the table's position and size are saved between sessions.
- If something goes wrong it prints one line in the console starting "[Fling Faster] Error in". Please report it with
  that line, for example in a comment on the plugin's page.

## Permissions

- Chat access (chatAccess, optional): to read other players' Fish Flingers hints from chat. Chat is read only from 4:30
  on the countdown in the waiting area until the game ends, and private messages are not read. It is the only
  permission, and everything else works without it.


## Special thanks
- Special thanks to Skillbert for the original Alt-1 fishflingers plugin. Although the algorithm used here is custom, the plugin is inspired from the original.
- Special thanks to GabrielleVivissi and Zimrilim for initial investigations and work on the lua plugin, which was referenced as a starting point for this one.