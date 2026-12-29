module Validations.Number where

import Data.Number (floor, isNaN)
import Effect (Effect)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Prelude
import Web.HTML.HTMLInputElement as HIE

valueAsNumber :: String -> HIE.HTMLInputElement -> Effect Number
valueAsNumber label el =
  HIE.valueAsNumber el >>=
    ( \numOrNan ->
        if isNaN numOrNan then throwMinsiError (InvalidInput label "[Number] Conversion to Number failed with NaN")
        else pure numOrNan
    )

-- | `valueAsNumber` in whole milliseconds (floored): the value the request carries for a subtitle cell.
flooredValueAsNumber :: String -> HIE.HTMLInputElement -> Effect Number
flooredValueAsNumber label el = floor <$> valueAsNumber label el
