module Test.Handlers.RecentArtistsSpec where

import Prelude

import Handlers.Inputs.RecentArtists (mergeRecent)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = describe "recently used artists" do
  it "puts the artist just used first" do
    mergeRecent "Pino Scotto" [ "Xah Lee", "Germano Mosconi" ] `shouldEqual` [ "Pino Scotto", "Xah Lee", "Germano Mosconi" ]

  it "does not repeat an artist, ignoring case, and moves it to the front" do
    mergeRecent "xah lee" [ "Pino Scotto", "Xah Lee" ] `shouldEqual` [ "xah lee", "Pino Scotto" ]

  it "keeps only the newest eight" do
    mergeRecent "j" [ "a", "b", "c", "d", "e", "f", "g", "h", "i" ] `shouldEqual` [ "j", "a", "b", "c", "d", "e", "f", "g" ]
