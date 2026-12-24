//go:build !windows

package main

import "time"

type benchClock struct{}

func newClock() benchClock { return benchClock{} }

func (clock benchClock) now() time.Time { return time.Now() }

func (clock benchClock) elapsedMicros(start time.Time) float64 {
	return float64(time.Since(start)) / 1000
}
