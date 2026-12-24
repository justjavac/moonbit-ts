package main

import (
	"syscall"
	"unsafe"
)

var kernel32 = syscall.NewLazyDLL("kernel32.dll")
var queryCounter = kernel32.NewProc("QueryPerformanceCounter")

type benchClock struct{ microsPerTick float64 }

func newClock() benchClock {
	var frequency int64
	ok, _, err := kernel32.NewProc("QueryPerformanceFrequency").Call(uintptr(unsafe.Pointer(&frequency)))
	if ok == 0 || frequency <= 0 {
		panic(err)
	}
	return benchClock{microsPerTick: 1e6 / float64(frequency)}
}

func (clock benchClock) now() int64 {
	var ticks int64
	ok, _, err := queryCounter.Call(uintptr(unsafe.Pointer(&ticks)))
	if ok == 0 {
		panic(err)
	}
	return ticks
}

func (clock benchClock) elapsedMicros(start int64) float64 {
	return float64(clock.now()-start) * clock.microsPerTick
}
