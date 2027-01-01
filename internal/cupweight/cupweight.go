// Package cupweight derives how much coffee ended up in the cup from the
// scale readings of a shot.
package cupweight

import "strings"

// maxStep is the largest change in grams between two consecutive samples
// (about 100 ms apart) that can still be coffee. Anything above it is the
// cup being touched, placed or lifted.
const maxStep = 3.0

// Tracker accumulates scale readings in chronological order. The zero
// value is ready to use.
//
// The last reading of a shot is not the yield: the machine keeps recording
// while it retracts the piston, which is exactly when people take the cup
// away. Tracker ignores steps larger than maxStep, still counts the drips
// that land after the pump stops, and stops listening at the first large
// step after that.
type Tracker struct {
	started, retracting, done bool

	prev   float64 // previous raw reading
	offset float64 // untared start plus the sum of all ignored steps
	best   float64
}

// Add feeds one reading and the machine status it was recorded under.
func (t *Tracker) Add(weight float64, status string) {
	if t.done {
		return
	}
	if strings.EqualFold(strings.TrimSpace(status), "retracting") {
		t.retracting = true
	}
	switch step := weight - t.prev; {
	case !t.started:
		t.started = true
		if weight > maxStep || weight < -maxStep {
			t.offset = weight
		}
	case step > maxStep || step < -maxStep:
		if t.retracting {
			t.done = true
			return
		}
		t.offset += step
	}
	t.prev = weight
	t.best = max(t.best, weight-t.offset)
}

// Final returns the yield in grams, or 0 when nothing usable was weighed.
func (t *Tracker) Final() float64 { return t.best }
