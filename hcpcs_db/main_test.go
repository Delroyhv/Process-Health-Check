package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestScanIssuesReadsLinesLargerThanScannerDefault(t *testing.T) {
	dir := t.TempDir()
	padding := strings.Repeat("x", 128*1024)
	content := "WARNING: " + padding + "\nERROR: after long line\n"
	if err := os.WriteFile(filepath.Join(dir, "health_report_test.log"), []byte(content), 0600); err != nil {
		t.Fatal(err)
	}

	issues, err := scanIssues(dir)
	if err != nil {
		t.Fatalf("scanIssues returned error: %v", err)
	}
	if len(issues) != 2 {
		t.Fatalf("got %d issues, want 2", len(issues))
	}
}

func TestScanIssuesRejectsLineOverConfiguredMaximum(t *testing.T) {
	dir := t.TempDir()
	content := "WARNING: " + strings.Repeat("x", maxReportLineBytes) + "\n"
	if err := os.WriteFile(filepath.Join(dir, "health_report_test.log"), []byte(content), 0600); err != nil {
		t.Fatal(err)
	}

	if _, err := scanIssues(dir); err == nil {
		t.Fatal("scanIssues accepted a line over the configured maximum")
	}
}
