package cupweight

import (
	"math"
	"testing"
)

func TestFinal(t *testing.T) {
	// pour is a steady 0.5 g per sample up to 40 g.
	pour := func(offset float64) []float64 {
		var ws []float64
		for w := 0.0; w <= 40; w += 0.5 {
			ws = append(ws, offset+w)
		}
		return ws
	}
	tests := []struct {
		name    string
		brewing []float64
		after   []float64 // recorded while retracting
		want    float64
	}{
		{"drips after the pump stops count", pour(0), []float64{41, 42, 42.5}, 42.5},
		{"cup lifted while retracting", pour(0), []float64{41, 42, -240.8}, 42},
		{"cup pressed down while retracting", pour(0), []float64{41, 254.3, 120, 41}, 41},
		{"scale not tared at the start", pour(273), []float64{274 + 40}, 41},
		{"cup bumped mid-shot", append(pour(0), 150, 40, 40.5), nil, 40.5},
		{"cup lifted mid-shot", append(pour(0), -60, -60), []float64{-60}, 40},
		{"nothing in the cup", []float64{0, 0, -0.2}, []float64{-0.1}, 0},
		{"no samples", nil, nil, 0},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var tr Tracker
			for _, w := range tt.brewing {
				tr.Add(w, "Extraction")
			}
			for _, w := range tt.after {
				tr.Add(w, "retracting")
			}
			if got := tr.Final(); math.Abs(got-tt.want) > 1e-9 {
				t.Errorf("Final() = %v, want %v", got, tt.want)
			}
		})
	}
}
