package main

import "testing"

func TestEnvBool(t *testing.T) {
	for _, c := range []struct {
		val     string
		want    bool
		wantErr bool
	}{
		{"", true, false}, {"1", true, false}, {"true", true, false}, {"TRUE", true, false},
		{"0", false, false}, {"false", false, false}, {"False", false, false},
		{"off", false, true}, {"no", false, true}, {"0 ", false, true}, {"garbage", false, true},
	} {
		t.Setenv("COACH_TEST_BOOL", c.val)
		got, err := envBool("COACH_TEST_BOOL", true)
		if (err != nil) != c.wantErr || (err == nil && got != c.want) {
			t.Errorf("%q: got %v, %v", c.val, got, err)
		}
	}
}
