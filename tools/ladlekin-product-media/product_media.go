package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"image"
	"image/jpeg"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"time"
	"unicode/utf8"

	"github.com/HugoSmits86/nativewebp"
	"github.com/gin-gonic/gin"
	"golang.org/x/image/draw"
	"golang.org/x/sync/singleflight"
)

const productAgent = "Ladlekin/1.0 (https://46.225.60.104/ladlekin/; product search)"
const maxProductPayload = 1 << 20
const maxStoredThumbnails = 6000

var productBarcode = regexp.MustCompile(`^[0-9]{8,14}$`)
var frontImageName = regexp.MustCompile(`^front(_[a-z]{2,3})?\.[0-9]+\.(200|400)\.jpg$`)
var errProductMissing = errors.New("product image unavailable")

type productSearchResult struct {
	data    []byte
	expires time.Time
}

type productMedia struct {
	directory string
	client    *http.Client
	photos    singleflight.Group
	slots     chan struct{}
	mu        sync.Mutex
	searches  map[string]productSearchResult
	fileCount int
	nextSweep time.Time
}

func registerProductMedia(router *gin.Engine, directory string) {
	media := &productMedia{
		directory: directory,
		client: &http.Client{
			Timeout: 7 * time.Second,
			CheckRedirect: func(_ *http.Request, _ []*http.Request) error {
				return http.ErrUseLastResponse
			},
		},
		slots: make(chan struct{}, 6), searches: make(map[string]productSearchResult),
	}
	router.GET("/api/v1/catalogue-search", media.search)
	router.GET("/api/v1/product-facts/:barcode", media.facts)
	router.GET("/api/v1/product-thumbnails/:file", media.thumbnail)
}

func (m *productMedia) get(ctx context.Context, endpoint, accept string) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", productAgent)
	req.Header.Set("Accept", accept)
	if req.URL.Host == "stores-api.zakaz.ua" {
		req.Header.Set("Accept-Language", "uk")
	}
	res, err := m.client.Do(req)
	if err != nil {
		return nil, err
	}
	defer res.Body.Close()
	if res.StatusCode == http.StatusNotFound {
		return nil, errProductMissing
	}
	if res.StatusCode != http.StatusOK {
		return nil, errors.New("upstream unavailable")
	}
	raw, err := io.ReadAll(io.LimitReader(res.Body, maxProductPayload+1))
	if err != nil || len(raw) > maxProductPayload {
		return nil, errors.New("invalid upstream response")
	}
	return raw, nil
}

func (m *productMedia) search(c *gin.Context) {
	query := strings.TrimSpace(c.Query("q"))
	if n := utf8.RuneCountInString(query); n < 2 || n > 100 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid search query"})
		return
	}
	lang := c.Query("lang")
	if lang != "uk" && lang != "ru" {
		lang = "en"
	}
	var endpoint string
	params := url.Values{"q": {query}}
	switch c.Query("source") {
	case "novus":
		endpoint = "https://stores-api.zakaz.ua/stores/48201070/products/search/"
		params.Set("per_page", "20")
	case "world":
		endpoint = "https://search.openfoodfacts.org/search"
		params.Set("page_size", "20")
		params.Set("langs", lang+",en")
		params.Set("fields", "code,product_name,product_name_ru,product_name_uk,product_name_en,brands,product_quantity,nutriments")
	default:
		c.JSON(http.StatusBadRequest, gin.H{"error": "unknown source"})
		return
	}
	key := endpoint + "?" + params.Encode()
	now := time.Now()
	m.mu.Lock()
	cached := m.searches[key]
	m.mu.Unlock()
	if now.Before(cached.expires) {
		c.Data(http.StatusOK, "application/json", cached.data)
		return
	}
	body, err := m.get(c.Request.Context(), key, "application/json")
	if err != nil || !json.Valid(body) {
		c.JSON(http.StatusBadGateway, gin.H{"error": "catalogue temporarily unavailable"})
		return
	}
	m.mu.Lock()
	if len(m.searches) >= 128 {
		clear(m.searches)
	}
	m.searches[key] = productSearchResult{body, now.Add(5 * time.Minute)}
	m.mu.Unlock()
	c.Data(http.StatusOK, "application/json", body)
}

func productEndpoint(code, fields string) string {
	return "https://world.openfoodfacts.org/api/v2/product/" + code + ".json?fields=" + url.QueryEscape(fields)
}

func (m *productMedia) facts(c *gin.Context) {
	code := c.Param("barcode")
	if !productBarcode.MatchString(code) {
		c.JSON(http.StatusBadRequest, gin.H{"error": "invalid barcode"})
		return
	}
	body, err := m.get(c.Request.Context(), productEndpoint(code, "nutriments,product_quantity"), "application/json")
	switch {
	case errors.Is(err, errProductMissing):
		c.Status(http.StatusNotFound)
	case err != nil || !json.Valid(body):
		c.Status(http.StatusBadGateway)
	default:
		c.Data(http.StatusOK, "application/json", body)
	}
}

func (m *productMedia) thumbnail(c *gin.Context) {
	code, ok := strings.CutSuffix(c.Param("file"), ".webp")
	if !ok || !productBarcode.MatchString(code) {
		c.Status(http.StatusNotFound)
		return
	}
	serve := func(data []byte, cache string) {
		c.Header("X-Ladlekin-Thumbnail", cache)
		c.Header("Cache-Control", "public, max-age=86400")
		c.Header("Link", "<https://world.openfoodfacts.org/product/"+code+">; rel=\"via\", <https://creativecommons.org/licenses/by-sa/3.0/>; rel=\"license\"")
		c.Data(http.StatusOK, "image/webp", data)
	}
	if data, found := m.cachedThumbnail(code); found {
		if len(data) == 0 {
			c.Status(http.StatusNotFound)
		} else {
			serve(data, "hit")
		}
		return
	}
	task := m.photos.DoChan(code, func() (any, error) {
		ctx, cancel := context.WithTimeout(context.Background(), 12*time.Second)
		defer cancel()
		select {
		case m.slots <- struct{}{}:
			defer func() { <-m.slots }()
		case <-ctx.Done():
			return nil, ctx.Err()
		}
		data, err := m.fetchThumbnail(ctx, code)
		if err == nil {
			m.saveThumbnail(code+".webp", data)
		} else if errors.Is(err, errProductMissing) {
			m.saveThumbnail(code+".missing", nil)
		}
		return data, err
	})
	select {
	case <-c.Request.Context().Done():
		return
	case result := <-task:
		switch {
		case errors.Is(result.Err, errProductMissing):
			c.Status(http.StatusNotFound)
		case result.Err != nil:
			c.Status(http.StatusServiceUnavailable)
		default:
			serve(result.Val.([]byte), "created")
		}
	}
}

func (m *productMedia) cachedThumbnail(code string) ([]byte, bool) {
	file := filepath.Join(m.directory, code+".webp")
	if stat, err := os.Stat(file); err == nil && time.Since(stat.ModTime()) < 30*24*time.Hour {
		if data, err := os.ReadFile(file); err == nil && len(data) > 0 {
			return data, true
		}
	}
	if stat, err := os.Stat(filepath.Join(m.directory, code+".missing")); err == nil && time.Since(stat.ModTime()) < 24*time.Hour {
		return nil, true
	}
	return nil, false
}

func (m *productMedia) saveThumbnail(name string, data []byte) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if time.Now().After(m.nextSweep) {
		if os.MkdirAll(m.directory, 0750) != nil {
			return
		}
		entries, err := os.ReadDir(m.directory)
		if err != nil {
			return
		}
		m.fileCount = 0
		for _, entry := range entries {
			code := strings.TrimSuffix(strings.TrimSuffix(entry.Name(), ".webp"), ".missing")
			if entry.IsDir() || !productBarcode.MatchString(code) || code == entry.Name() {
				continue
			}
			lifetime := 30 * 24 * time.Hour
			if strings.HasSuffix(entry.Name(), ".missing") {
				lifetime = 24 * time.Hour
			}
			if info, err := entry.Info(); err == nil && time.Since(info.ModTime()) >= lifetime {
				if os.Remove(filepath.Join(m.directory, entry.Name())) == nil {
					continue
				}
			}
			m.fileCount++
		}
		m.nextSweep = time.Now().Add(time.Hour)
	}
	if m.fileCount >= maxStoredThumbnails {
		return
	}
	file, err := os.CreateTemp(m.directory, ".thumbnail-")
	if err != nil {
		return
	}
	defer os.Remove(file.Name())
	_, writeErr := file.Write(data)
	err = file.Close()
	if writeErr != nil || err != nil {
		return
	}
	destination := filepath.Join(m.directory, name)
	_, existing := os.Stat(destination)
	if os.Rename(file.Name(), destination) == nil && os.IsNotExist(existing) {
		m.fileCount++
	}
}

func approvedProductImage(raw, code string) bool {
	u, err := url.Parse(raw)
	if err != nil || u.Scheme != "https" || u.User != nil || u.RawQuery != "" || u.Fragment != "" ||
		(u.Host != "images.openfoodfacts.org" && u.Host != "static.openfoodfacts.org") {
		return false
	}
	path, ok := strings.CutPrefix(u.Path, "/images/products/")
	if !ok {
		return false
	}
	parts := strings.Split(path, "/")
	return len(parts) >= 2 && strings.Join(parts[:len(parts)-1], "") == code && frontImageName.MatchString(parts[len(parts)-1])
}

func (m *productMedia) fetchThumbnail(ctx context.Context, code string) ([]byte, error) {
	body, err := m.get(ctx, productEndpoint(code, "image_front_small_url"), "application/json")
	if err != nil {
		return nil, err
	}
	var info struct {
		Product struct {
			Front string `json:"image_front_small_url"`
		} `json:"product"`
	}
	if err := json.Unmarshal(body, &info); err != nil {
		return nil, err
	}
	if !approvedProductImage(info.Product.Front, code) {
		return nil, errProductMissing
	}
	raw, err := m.get(ctx, info.Product.Front, "image/jpeg")
	if err != nil {
		return nil, err
	}
	return resizeProductPhoto(raw)
}

func resizeProductPhoto(in []byte) ([]byte, error) {
	size, err := jpeg.DecodeConfig(bytes.NewReader(in))
	if err != nil || size.Width == 0 || size.Height == 0 || size.Width > 2048 || size.Height > 2048 {
		return nil, errors.New("invalid product photograph")
	}
	source, err := jpeg.Decode(bytes.NewReader(in))
	if err != nil {
		return nil, err
	}
	width, height := size.Width, size.Height
	if edge := max(width, height); edge > 160 {
		width, height = max(1, width*160/edge), max(1, height*160/edge)
	}
	out := image.NewRGBA(image.Rect(0, 0, width, height))
	draw.ApproxBiLinear.Scale(out, out.Bounds(), source, source.Bounds(), draw.Src, nil)
	var buffer bytes.Buffer
	err = nativewebp.Encode(&buffer, out, &nativewebp.Options{CompressionLevel: nativewebp.BestSpeed})
	return buffer.Bytes(), err
}
