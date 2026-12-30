-- | Pure rules of the "Generate draft" control (#190): when it is shown or
-- | disabled (and why), the order of the generated rows and which rows are
-- | flagged for review.
module Model.AutoSubDraft
  ( DraftControl(..)
  , DraftControlInput
  , draftControl
  , sortedDraftRows
  , isLowConfidence
  , lowConfidenceThreshold
  ) where

import Prelude

import Contracts.Api (AutoSubDraftRow)
import Data.Array (sortBy)
import Data.Maybe (Maybe, maybe)
import Data.Int (round, toNumber)
import Data.Number (isNaN)
import Data.Ord.Down (Down(..))
import Data.Time.Duration (Milliseconds(..))
import Model.State.State (DurationRange(..), Subtitle(..))
import Validations.ClipValidation (isValidRange)

data DraftControl
  = DraftHidden
  | DraftDisabled String -- ^ the explanation shown to the user
  | DraftReady

derive instance Eq DraftControl

instance Show DraftControl where
  show = case _ of
    DraftHidden -> "DraftHidden"
    DraftDisabled why -> "DraftDisabled " <> show why
    DraftReady -> "DraftReady"

type DraftControlInput =
  { enabled :: Boolean -- ^ a provider other than off is active
  , maxSeconds :: Int -- ^ the service's clip length cap
  , hasSource :: Boolean
  , locked :: Boolean -- ^ an Apply run is in progress
  , busy :: Boolean -- ^ a draft is being generated
  , cutStartMs :: Number
  , cutEndMs :: Number
  }

-- | Shown only while a provider is enabled; disabled, with the reason, while
-- | there is no source, the cut is invalid or longer than the cap, or a run
-- | is in progress.
draftControl :: DraftControlInput -> DraftControl
draftControl i
  | not i.enabled = DraftHidden
  | i.busy = DraftDisabled "Generating the draft…"
  | i.locked = DraftDisabled "Wait for Apply to finish"
  | not i.hasSource = DraftDisabled "Enter a video URL or choose a local file first"
  | invalidRange i = DraftDisabled "End must be more than 100 ms after Start"
  | cutLengthMs i > capMs i = DraftDisabled (overCapMessage i)
  | otherwise = DraftReady

invalidRange :: DraftControlInput -> Boolean
invalidRange i = isNaN i.cutStartMs || isNaN i.cutEndMs || not (isValidRange i.cutStartMs i.cutEndMs)

cutLengthMs :: DraftControlInput -> Number
cutLengthMs i = i.cutEndMs - i.cutStartMs

capMs :: DraftControlInput -> Number
capMs i = toNumber i.maxSeconds * 1000.0

overCapMessage :: DraftControlInput -> String
overCapMessage i =
  "Drafts are limited to clips of "
    <> show i.maxSeconds
    <> " s or less (this cut is "
    <> seconds (cutLengthMs i)
    <> " s). Shorten the cut to enable."

-- | Seconds with at most one decimal: `32`, `31.4`.
seconds :: Number -> String
seconds ms =
  let
    tenths = round (ms / 100.0)
  in
    if tenths `mod` 10 == 0 then show (tenths / 10) else show (toNumber tenths / 10.0)

-- | Rows below this word confidence are flagged for review (spec:
-- | autosub_low_confidence).
lowConfidenceThreshold :: Number
lowConfidenceThreshold = 0.5

-- | Manual rows and rows from providers that report no confidence are never flagged.
isLowConfidence :: Maybe Number -> Boolean
isLowConfidence = maybe false (_ < lowConfidenceThreshold)

-- | The subtitle table lists the latest start first.
sortedDraftRows :: Array AutoSubDraftRow -> Array AutoSubDraftRow
sortedDraftRows = sortBy (comparing (Down <<< startMs))
  where
  startMs row = case row.subtitle of
    Subtitle { videoPosition: DurationRange { start: Milliseconds s } } -> s
