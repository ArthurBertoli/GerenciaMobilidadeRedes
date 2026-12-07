# Abre um .docx no Word, atualiza o sumário e os campos, salva e exporta um PDF.
# Uso: powershell -ExecutionPolicy Bypass -File atualizar_no_word.ps1 <arquivo.docx> <saida.pdf>
param([Parameter(Mandatory)] [string] $Docx, [Parameter(Mandatory)] [string] $Pdf)

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0
try {
    $doc = $word.Documents.Open((Resolve-Path $Docx).Path)
    foreach ($toc in $doc.TablesOfContents) { $toc.Update() }
    $doc.Fields.Update() | Out-Null
    foreach ($toc in $doc.TablesOfContents) { $toc.Update() }   # de novo: números de página finais
    $doc.Save()
    $doc.ExportAsFixedFormat($Pdf, 17)   # 17 = PDF
    $paginas = $doc.ComputeStatistics(2)  # 2 = páginas
    $doc.Close()
    Write-Output "ok: $paginas páginas -> $Pdf"
} finally {
    $word.Quit()
    [System.Runtime.InteropServices.Marshal]::ReleaseComObject($word) | Out-Null
}
