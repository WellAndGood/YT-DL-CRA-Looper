package main

import "testing"

func TestTitleToName(t *testing.T) {
	cases := map[string]string{
		"Destiny's Biggest Opp Is FINISHED":                     "Destinys_Biggest_Opp_Is_Finished",
		"  multiple   spaces here ":                             "Multiple_Spaces_Here",
		"Rock/Pop & Jazz!!!":                                    "Rockpop_Jazz",
		"A very long title that definitely exceeds forty chars": "A_Very_Long_Title_That_Definitely",
		"":                                                      "video",
	}
	for in, want := range cases {
		if got := titleToName(in, 40); got != want {
			t.Errorf("titleToName(%q) = %q, want %q", in, got, want)
		}
		if got := titleToName(in, 40); len(got) > 40 {
			t.Errorf("titleToName(%q) length %d > 40", in, len(got))
		}
	}
}

func TestPadTime(t *testing.T) {
	cases := map[string]string{
		"0:15":  "0015",
		"1:02":  "0102",
		"2:05":  "0205",
		"15:20": "1520",
		"0:00":  "0000",
		"":      "0000",
		"95":    "0135", // 95 seconds -> 1:35
	}
	for in, want := range cases {
		if got := padTime(in); got != want {
			t.Errorf("padTime(%q) = %q, want %q", in, got, want)
		}
	}
}

func TestExampleFilename(t *testing.T) {
	// Title + times portion of: 20261206-1637-Destinys_Biggest_Opp_Is_Finished-0015-0102
	name := titleToName("Destiny's Biggest Opp Is FINISHED", 40) + "-" + padTime("0:15") + "-" + padTime("1:02")
	want := "Destinys_Biggest_Opp_Is_Finished-0015-0102"
	if name != want {
		t.Errorf("got %q, want %q", name, want)
	}
}
