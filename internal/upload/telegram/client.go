package telegram

import (
	"time"

	tele "gopkg.in/telebot.v3"
)

type Client struct {
	bot    *tele.Bot
	chatID int64
}

func New(token string, chatID int64) *Client {
	return &Client{
		bot: &tele.Bot{
			Token:  token,
			Poller: &tele.LongPoller{Timeout: 60 * time.Second},
		},
		chatID: chatID,
	}
}
