package main

import (
	"context"
	"fmt"
	"log"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"

	"github.com/CyberCat2033/finepost/internal/media"
	"github.com/CyberCat2033/finepost/internal/models"
	"github.com/CyberCat2033/finepost/internal/upload/telegram"
	env "github.com/joho/godotenv"
)

func main() {
	log.SetOutput(os.Stdout)
	err := env.Load(".env")
	if err != nil {
		log.Fatal("Error loading .env file")
	}
	fmt.Println("FinePost start")
	chatID, err := strconv.ParseInt(os.Getenv("CHAT_ID"), 10, 64)
	if err != nil {
		log.Fatal("Invalid CHAT_ID")
	}
	client := telegram.New(os.Getenv("TELEGRAM_TOKEN"), chatID)

	if err := client.Auth(); err != nil {
		log.Fatal("Telegram authorization failed")
	}

	err = client.Verbose()
	if err != nil {
		log.Fatal(err.Error())
	}
	err = test(client, "./test")
	if err != nil {
		log.Fatal("Telegram upload failed")
	}
}

func test(client *telegram.Client, path string) error {
	entries, err := os.ReadDir(path)
	if err != nil {
		return err
	}

	tmpDir := filepath.Join(path, "tmp")
	if err := os.MkdirAll(tmpDir, 0o755); err != nil {
		return err
	}

	jobs := make(chan os.DirEntry)
	results := make(chan string)
	errCh := make(chan error, 1)

	var wg sync.WaitGroup

	// =====================
	// WORKERS
	// =====================
	worker := func() {
		defer wg.Done()

		for entry := range jobs {
			if entry.IsDir() {
				continue
			}

			ext := strings.ToLower(filepath.Ext(entry.Name()))
			if ext != ".jpg" && ext != ".png" {
				continue
			}

			inPath := filepath.Join(path, entry.Name())
			outPath := filepath.Join(tmpDir, entry.Name())

			if err := media.Resize(inPath, outPath); err != nil {
				errCh <- err
				return
			}

			results <- outPath
		}
	}

	// запускаем workers
	workerCount := 4
	wg.Add(workerCount)

	for i := 0; i < workerCount; i++ {
		go worker()
	}

	// =====================
	// FEED JOBS
	// =====================
	go func() {
		for _, entry := range entries {
			jobs <- entry
		}
		close(jobs)
	}()

	// =====================
	// COLLECT RESULTS
	// =====================
	var files []string
	done := make(chan struct{})

	go func() {
		wg.Wait()
		close(results)
		done <- struct{}{}
	}()

	for {
		select {
		case f := <-results:
			if f != "" {
				files = append(files, f)
			}

		case err := <-errCh:
			return err

		case <-done:
			goto BUILD_POST
		}
	}

BUILD_POST:

	testPost := models.Post{
		Title:       "Title Test",
		Description: "Test description \n HI",
		MediaPaths:  files,
	}

	return client.Upload(context.Background(), &testPost)
}

// func test(client *telegram.Client, path string) error {
// 	entries, err := os.ReadDir(path)
// 	if err != nil {
// 		return err
// 	}
// 	var files []string
// 	err = os.MkdirAll(filepath.Join(path, "tmp"), 0o755)
// 	if err != nil {
// 		return err
// 	}
// 	for _, entry := range entries {
// 		if !entry.IsDir() &&
// 			(filepath.Ext(entry.Name()) == ".jpg" || filepath.Ext(entry.Name()) == ".png") {
// 			file := filepath.Join(path, entry.Name())
// 			mediaPath := filepath.Join(path, "tmp", entry.Name())
// 			err = media.Resize(file, mediaPath)
// 			if err != nil {
// 				return err
// 			}
// 			files = append(files, mediaPath)
// 		}
// 	}
//
// 	testPost := models.Post{
// 		Title:       "Title Test",
// 		Description: "Test description \n HI",
// 		MediaPaths:  files,
// 	}
// 	err = client.Upload(context.Background(), &testPost)
// 	if err != nil {
// 		return err
// 	}
// 	return nil
// }
