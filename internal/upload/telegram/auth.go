package telegram

import (
	"log"

	tele "gopkg.in/telebot.v3"
)

func (c *Client) Auth() error {
	b, err := tele.NewBot(tele.Settings{
		Token:  c.bot.Token,
		Poller: c.bot.Poller,
	})
	if err != nil {
		return err
	}
	c.bot = b
	log.Print("Telegram bot authorized")
	return nil
}
