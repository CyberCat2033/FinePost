package telegram

import (
	"context"
	"fmt"
	"log"
	"strings"
	"time"

	"github.com/CyberCat2033/finepost/internal/models"
	tele "gopkg.in/telebot.v3"
)

const maxMedia = 10

func (c *Client) Upload(ctx context.Context, post *models.Post) error {
	post.Status = models.StatusPublishing
	log.Printf("fa")
	albs := createAlbum(post)
	for i, album := range albs {
		if err := checkCtx(ctx); err != nil {
			return err
		}
		for {
			_, err := c.bot.SendAlbum(tele.ChatID(c.chatID), album, &tele.SendOptions{
				ParseMode: tele.ModeHTML,
			})
			if err == nil {
				log.Printf("Message %d sent", i+1)
				break
			}
			log.Println(err)
			if strings.Contains(err.Error(), "429") {
				time.Sleep(5 * time.Second)
				continue
			}

			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-time.After(300 * time.Millisecond):
			}
		}
	}
	return nil
}

func checkCtx(ctx context.Context) error {
	select {
	case <-ctx.Done():
		return ctx.Err()
	default:
		return nil
	}
}

func createAlbum(post *models.Post) []tele.Album {
	var albums []tele.Album
	for i := 0; i < len(post.MediaPaths); i += maxMedia {
		end := i + maxMedia
		if end > len(post.MediaPaths) {
			end = len(post.MediaPaths)
		}
		var album tele.Album
		for j := i; j < end; j++ {
			photo := &tele.Photo{
				File: tele.FromDisk(post.MediaPaths[j]),
			}
			if i == 0 && j == 0 {
				photo.Caption = "<b>" + post.Title + "</b>\n" + post.Description
			}
			album = append(album, photo)
		}
		albums = append(albums, album)

	}
	return albums
}

func (c *Client) Verbose() error {
	if c.bot == nil {
		return fmt.Errorf("bot is not initialized")
	}
	bot := c.bot
	log.Printf("Authorized on account %s", bot.Me.Username)
	log.Printf("Client ChatID: %d", c.chatID)
	chat, err := bot.ChatByID(c.chatID)
	if err != nil {
		return err
	}
	log.Printf("Chat Title: %s", chat.Title)
	return nil
}
