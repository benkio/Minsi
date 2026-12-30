-- | Provider reply parsing for the automatic subtitle drafts (#188).
module Test.AutoSub.ParsersSpec where

import Prelude

import AutoSub.Parsers (parseGemini, parseJson3, parseWhisperCpp)
import Data.Either (Either(..), isLeft)
import Data.Maybe (Maybe(..))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)

spec :: Spec Unit
spec = describe "automatic subtitle provider parsers" do
  describe "gemini" do
    it "reads word_info annotations, rounding times down to whole ms, with no confidence" do
      parseGemini
        """{"steps":[{"content":[{"annotations":[
        {"type":"word_info","text":" Ciao ","start_offset":"0.100s","end_offset":"0.4509s"},
        {"type":"other","text":"x"},
        {"type":"word_info","text":"a","start_offset":"0.5s","end_offset":"0.6s"}]}]}]}"""
        `shouldEqual` Right
          [ { text: "Ciao", startMs: 100, endMs: 450, confidence: Nothing }
          , { text: "a", startMs: 500, endMs: 600, confidence: Nothing }
          ]
    it "fails when there are no words" do
      parseGemini """{"steps":[]}""" `shouldSatisfy` isLeft
      parseGemini "not json" `shouldSatisfy` isLeft

  describe "whisper.cpp" do
    it "reads one word per entry with the mean probability of non-special tokens" do
      parseWhisperCpp
        """{"transcription":[
        {"text":" ciao","offsets":{"from":120,"to":480},"tokens":[{"text":"[_BEG_]","p":0.99},{"text":" ci","p":0.8},{"text":"ao","p":0.6}]},
        {"text":"  ","offsets":{"from":480,"to":500},"tokens":[]},
        {"text":" tutti","offsets":{"from":500,"to":900}}]}"""
        `shouldEqual` Right
          [ { text: "ciao", startMs: 120, endMs: 480, confidence: Just 0.7 }
          , { text: "tutti", startMs: 500, endMs: 900, confidence: Nothing }
          ]

  describe "ytdlp (json3 captions)" do
    it "uses per-word offsets of automatic captions, relative to the clip start" do
      parseJson3 10000 5000
        """{"events":[{"tStartMs":10000,"dDurationMs":1000,"segs":[
        {"utf8":"ciao"},{"utf8":" a","tOffsetMs":400},{"utf8":" tutti","tOffsetMs":700}]}]}"""
        `shouldEqual` Right
          [ { text: "ciao", startMs: 0, endMs: 400, confidence: Nothing }
          , { text: "a", startMs: 400, endMs: 700, confidence: Nothing }
          , { text: "tutti", startMs: 700, endMs: 1000, confidence: Nothing }
          ]
    it "drops words outside the clip" do
      parseJson3 10000 1000
        """{"events":[
        {"tStartMs":5000,"dDurationMs":1000,"segs":[{"utf8":"prima"}]},
        {"tStartMs":10500,"dDurationMs":400,"segs":[{"utf8":"dentro"}]},
        {"tStartMs":12000,"dDurationMs":400,"segs":[{"utf8":"dopo"}]},
        {"tStartMs":13000}]}"""
        `shouldEqual` Right [ { text: "dentro", startMs: 500, endMs: 900, confidence: Nothing } ]
