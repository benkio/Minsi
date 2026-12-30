-- | Marks generated draft rows that need review (#190). A row carries its
-- | draft confidence in `data-confidence`; low ones are flagged visibly and
-- | for assistive technology. Manual rows carry nothing and are never flagged.
module Handlers.Subtitles.SubtitleConfidence
  ( markRowConfidence
  , clearRowConfidence
  ) where

import Prelude

import Data.Maybe (Maybe, maybe)
import Effect (Effect)
import Model.AutoSubDraft (isLowConfidence)
import Web.DOM.Element (Element, removeAttribute, setAttribute)

confidenceAttribute :: String
confidenceAttribute = "data-confidence"

lowConfidenceAttribute :: String
lowConfidenceAttribute = "data-low-confidence"

lowConfidenceTitle :: String
lowConfidenceTitle = "Low confidence: please review this row"

markRowConfidence :: Maybe Number -> Element -> Effect Unit
markRowConfidence confidence row = do
  clearRowConfidence row
  maybe (pure unit) (\c -> setAttribute confidenceAttribute (show c) row) confidence
  when (isLowConfidence confidence) do
    setAttribute lowConfidenceAttribute "true" row
    setAttribute "title" lowConfidenceTitle row

-- | A row cloned from a draft row must not inherit its confidence.
clearRowConfidence :: Element -> Effect Unit
clearRowConfidence row = do
  removeAttribute confidenceAttribute row
  removeAttribute lowConfidenceAttribute row
  removeAttribute "title" row
