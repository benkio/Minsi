module Validations.OutputFilenameValidation where

import Prelude

import Data.String (length)
import Data.Validation.Semigroup (V, invalid)
import Model.ValidationErrors (ValidationErrors, fromSingleton)
import Validations.ClipValidation (isValidOutputName, maxOutputNameLength)

outputFilenameValidation :: String -> String -> V ValidationErrors String
outputFilenameValidation id v
  | isValidOutputName v = pure v
  | length v > maxOutputNameLength = invalid (fromSingleton id ("Length must be max " <> show maxOutputNameLength <> " chars. Got: " <> show (length v)))
  | otherwise = invalid (fromSingleton id "Format must be: prefix_Name (1-5 lowercase letters, underscore, then capitalized letters/numbers; must not end in 'Gif')")
