#include <math.h>

typedef struct {
    double x, y, scale;
} PDFNoteExportLayout;

static inline PDFNoteExportLayout PDFNoteFitOnPage(double pageWidth, double pageHeight,
                                                   double noteWidth, double noteHeight,
                                                   double normalizedX, double normalizedY) {
    double margin = fmin(1.0, fmin(pageWidth, pageHeight) * 0.1);
    double scale = fmin(1.0, fmin((pageWidth - 2.0 * margin) / noteWidth,
                                 (pageHeight - 2.0 * margin) / noteHeight));
    return (PDFNoteExportLayout){
        fmax(margin, fmin(normalizedX * pageWidth, pageWidth - margin - noteWidth * scale)),
        fmax(margin, fmin(normalizedY * pageHeight, pageHeight - margin - noteHeight * scale)),
        scale
    };
}
