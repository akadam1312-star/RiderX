--!strict
-- The one-time offer to try infinite mode, shown after a level to players who have never
-- ridden it: reach TARGET points in one run and get SHARDS shards, once ever. The card is
-- client/InfiniteOfferUi. The server decides who gets the offer and pays it
-- (ProfileData.offerInfinite and payInfiniteOffer).
--
-- Pressing LATER only closes the card. The goal stays open until it is reached.

local InfiniteOffer = {}

-- Our test riders reach 15 in about one run in three, so it takes a new player a few goes.
InfiniteOffer.TARGET = 15
InfiniteOffer.SHARDS = 20
-- Levels finished (not counting the tutorial) before the card comes. It used to come after the
-- first one, and most new players never got to level 2: let them get into the levels first.
InfiniteOffer.AFTER = 3

-- "none": not for this player (not enough levels finished yet, or they know infinite already).
-- "ready": show the card at the end of the next level. "open": shown, goal not reached yet.
export type State = "none" | "ready" | "open" | "done"

export type Facts = {
	levels: number, -- levels finished, not counting the tutorial
	best: number, -- infinite high score
	offered: boolean, -- the card was shown
	paid: number, -- shards the goal has paid
}

function InfiniteOffer.state(f: Facts): State
	if f.paid > 0 then
		return "done"
	elseif f.offered then
		return "open"
	end
	return if f.levels >= InfiniteOffer.AFTER and f.best == 0 then "ready" else "none"
end

-- What the end of an infinite run says about the goal, or nil if it says nothing.
-- `paid`: shards the goal paid for this run.
function InfiniteOffer.line(state: State, score: number, paid: number): string?
	if paid > 0 then
		return `{InfiniteOffer.TARGET} points reached: +{paid} shards!`
	elseif state == "open" and score < InfiniteOffer.TARGET then
		local left = InfiniteOffer.TARGET - score
		return `{left} more point{if left == 1 then "" else "s"} for {InfiniteOffer.SHARDS} shards`
	end
	return nil
end

return InfiniteOffer
