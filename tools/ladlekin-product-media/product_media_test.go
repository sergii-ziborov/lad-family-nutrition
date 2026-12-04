package main

import (
	"bytes"
	"fmt"
	"image"
	"image/color"
	"image/jpeg"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
	"golang.org/x/image/webp"
)

type productTransportFunc func(*http.Request) (*http.Response, error)

func (f productTransportFunc) RoundTrip(r *http.Request) (*http.Response, error) {
	return f(r)
}

func TestProductThumbnailsUseOnlyTheMatchingSelectedFront(t *testing.T) {
	code := "7290000178707"
	good := "https://images.openfoodfacts.org/images/products/729/000/017/8707/front_he.4.200.jpg"
	if !approvedProductImage(good, code) {
		t.Fatal("the selected photo should be accepted")
	}
	for _, bad := range []string{
		strings.Replace(good, "images.openfoodfacts.org", "images.openfoodfacts.org.example", 1),
		strings.Replace(good, "8707/front", "8708/front", 1),
		strings.Replace(good, "front_he", "ingredients_he", 1),
	} {
		if approvedProductImage(bad, code) {
			t.Errorf("accepted unrelated source: %s", bad)
		}
	}
}

func TestProductThumbnailIsResizedAndServedFromDisk(t *testing.T) {
	source := image.NewRGBA(image.Rect(0, 0, 300, 200))
	source.Set(150, 100, color.RGBA{220, 180, 141, 255})
	var jpegPhoto bytes.Buffer
	if err := jpeg.Encode(&jpegPhoto, source, nil); err != nil {
		t.Fatal(err)
	}
	hits := 0
	media := &productMedia{
		directory: t.TempDir(), slots: make(chan struct{}, 1),
		client: &http.Client{Transport: productTransportFunc(func(req *http.Request) (*http.Response, error) {
			hits++
			var body io.Reader
			switch req.URL.Host {
			case "world.openfoodfacts.org":
				body = strings.NewReader(`{"product":{"image_front_small_url":"https://images.openfoodfacts.org/images/products/729/000/017/8707/front_he.4.200.jpg"}}`)
			case "images.openfoodfacts.org":
				body = bytes.NewReader(jpegPhoto.Bytes())
			default:
				return nil, fmt.Errorf("unexpected upstream %s", req.URL.Host)
			}
			return &http.Response{StatusCode: 200, Body: io.NopCloser(body), Header: make(http.Header)}, nil
		})},
	}
	router := gin.New()
	router.GET("/product-thumbnails/:file", media.thumbnail)
	for _, cache := range []string{"created", "hit"} {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/product-thumbnails/7290000178707.webp", nil))
		if w.Code != 200 || w.Header().Get("X-Ladlekin-Thumbnail") != cache || w.Header().Get("Content-Type") != "image/webp" {
			t.Fatalf("expected %s, got %d %v", cache, w.Code, w.Header())
		}
		cfg, err := webp.DecodeConfig(bytes.NewReader(w.Body.Bytes()))
		if err != nil || cfg.Width != 160 || cfg.Height != 106 {
			t.Fatalf("unexpected thumbnail dimensions %v: %v", cfg, err)
		}
	}
	if hits != 2 {
		t.Fatalf("the second request should avoid upstream; saw %d requests", hits)
	}
}
