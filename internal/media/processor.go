package media

import (
	"github.com/disintegration/imaging"
)

const maxSize = 1920

func Resize(inPath, outPath string) error {
	img, err := imaging.Open(inPath)
	if err != nil {
		return err
	}
	bounds := img.Bounds()
	w, h := bounds.Dx(), bounds.Dy()

	if w > h {
		if w > maxSize {
			img = imaging.Resize(img, maxSize, 0, imaging.Lanczos)
		}
	} else {
		if h > maxSize {
			img = imaging.Resize(img, 0, maxSize, imaging.Lanczos)
		}
	}
	return imaging.Save(img, outPath, imaging.JPEGQuality(86))
}
