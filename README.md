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
  and only tackles that could still be the right one are suggested.
- Once every fish at a habitat is found, the tackle shown there is for its heaviest fish.

## The table

- One row per fish: Fish, Habitat, Weight, Bait, Hook and Distance. A cell shows "?" while nothing is known, the one or
  two choices left, or how many are left ("3 left").
- Green marks what is confirmed: a fish's name once the game counts it caught at 100%, and a part once only one choice
  is left.
- Yellow marks a part narrowed only by another player's hint, until the fish's tackle is found.
- Hold Alt and drag the table to move it. It stays where you leave it. The Hide the table setting hides it, and the
  highlights still guide you.

## Where to fish

- While you are away from the habitat to fish next, "GO TO LAKE" (or the river, beach or docks) shows under the control
  panel, over the minigames button.
- With Navigation on, the habitat's outline is drawn on the ground, with a route from you to beside its nearest barrel.
  Both hide while you stand in the habitat. With Navigation off, the habitat to fish next is only named, and the tackle
  shown is for the habitat you are at.
- While tackles are still unknown, you stay at a habitat until its fish are found, then move on through the docks, lake,
  river and beach. Once every tackle is found, the plugin picks the least depleted habitat, then the heaviest fish,
  then, with Navigation on, the nearest habitat by walking distance.
- Fish heaviest to depletion keeps you at the heaviest fish's habitat until it depletes a level.
- Stop when all tackles are found stops navigation once every tackle is found. The highlights still show the best tackle
  for the habitat you are at.

## Ratings

- "OPEN RATINGS" and a flashing outline on the Ratings button ask you to open the Ratings interface while it shows
  something the plugin still needs: which habitat a fish lives at, or a found fish's weight class. The plugin reads it
  as you open it.

## Hints

- The fisherman's hint is read from his dialogue, with full-screen dialogue on or off.
- In the waiting area, from 4:30 on the countdown, "GET HINT" in the minigame window reminds you to ask the fisherman.
  Once you have your hint it shows there under "Hint to share:" as shorthand to type in chat for others, such as "bass
  bw".
- With the chat permission, other players' hints are read from chat from 4:30 on the countdown until a few seconds into
  the game. Shorthand works, such as "salmon dbl", "cod 1-2" or "trout g moth". Private messages are not read.
- Hints from other players can be wrong, so they are checked against everything else known. A hint that contradicts the
  rest is set aside, and what the others narrow shows in yellow until it is confirmed.

## Quick-cast indicator and big fish guard

- Quick-cast indicator: after a perfect catch with a tackle already found, a green box on Cast shrinks to nothing over
  the tick in which you can cast again.
- Big fish guard: while a big fish is hooked, Cast is covered and clicks on it are blocked, so a stray click can't cast
  again and lose the fish. Cast isn't outlined then either.

## Getting started

1. Install Fling Faster and PrettyUI 1.4.x or greater, which it needs.
2. Allow chat access when asked if you want other players' hints read from chat. Everything else works without it.
3. Go to Fish Flingers. The table opens in the waiting area when the countdown to the next game starts, and the
   highlights start with the game.
4. Change what it shows on its settings page.

## Settings

| Setting | Default | What it does |
|---|---|---|
| Quick-cast indicator | On | The shrinking box on Cast after a perfect catch with a found tackle. |
| Big fish guard | On | Covers Cast while a big fish is hooked. |
| Hide the table | Off | Hides the table; the highlights still guide you. |
| Navigation | On | Draws the way to the habitat to fish next; when off, it is only named. |
| Fish heaviest to depletion | Off | Needs Navigation. Stays at the heaviest fish's habitat until it depletes a level. |
| Stop when all tackles are found | Off | Needs Navigation. Stops navigation once every tackle is found. |

## Good to know

- The plugin only does anything at Fish Flingers. Elsewhere it only checks where you are when you change area.
- It never clicks, casts or types for you: every click and chat message is your own.
- While its messages show, it hides the game's minigames button under "GO TO" and "OPEN RATINGS", and in the waiting
  area the minigame window's line saying no minigame is active, under the hint. They show again once the message goes.
- It changes none of your game settings, and no data is sent anywhere. Only plugin settings are saved between sessions.
- If something goes wrong it prints one line in the console starting "[Fling Faster] Error in". Please report it with
  that line, for example in a comment on the plugin's page.

## Permissions

- Chat access (chatAccess, optional): to read other players' Fish Flingers hints from chat. Chat is read only from 4:30
  on the countdown in the waiting area until about 3 seconds into a game, and private messages are not read. It is the
  only permission, and everything else works without it.


## Special thanks
- Special thanks to Skillbert for the original Atl-1 fishflingers plugin. Although the algorithm used here is custom, the plugin in inspired from the original.
- Special thanks to GabrielleVivissi and Zimrilim for initial investigations and work on the lua plugin, which was referenced as a starting point for this one.