# Ladlekin grocery search media

Copy this folder's Go files into a temporary copy of the existing `ladlekin-web`
module. Pin `github.com/HugoSmits86/nativewebp@v1.3.0` in that module and call
`registerProductMedia(router, filepath.Join(env("LADLEKIN_DATA", "/var/lib/ladlekin"), "product-thumbnails"))`
in `newRouter` after registering recovery middleware. Add the `path/filepath`
import to `main.go` and run the module's Go tests before building. The running
service's existing state directory holds the thumbnail cache.

The iOS app uses the site's existing `/api/v1/prices` for Shufersal and the
routes below for the additional providers.

- GET `/api/v1/catalogue-search` takes `source=novus|world`, `q` and `lang=en|ru|uk`.
- GET `/api/v1/product-facts/{barcode}` loads label data from Open Food Facts.
- GET `/api/v1/product-thumbnails/{barcode}.webp` serves the selected Open Food Facts front photo at up to 160 pixels. The response links to the product and the CC BY-SA 3.0 license.

Search responses stay in memory for five minutes. Resized photos and negative
lookups use a bounded disk cache. There is no caller-supplied upstream URL.
