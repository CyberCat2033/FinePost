package models

type PostStatus string

const (
	StatusPending    PostStatus = "pending"    // В очереди
	StatusAIAnalysis PostStatus = "analyzing"  // Нейронка думает
	StatusPublishing PostStatus = "publishing" // В процессе загрузки
	StatusCompleted  PostStatus = "completed"  // Успешно везде
	StatusFailed     PostStatus = "failed"     // Что-то пошло не так
)

type Post struct {
	ID          string
	Title       string
	Description string
	Tags        []string
	MediaPaths  []string
	Status      PostStatus
}
