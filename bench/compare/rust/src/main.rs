use std::{env, fs, hint::black_box, path::Path, time::Instant};

use oxc_allocator::Allocator;
use oxc_parser::{ParseOptions, Parser as OxcParser};
use oxc_span::SourceType;
use swc_common::{FileName, SourceMap, sync::Lrc};
use swc_ecma_parser::{Parser as SwcParser, StringInput, Syntax, TsSyntax, lexer::Lexer};

fn sample(batch: usize, samples: usize, mut parse: impl FnMut() -> usize) -> (usize, Vec<f64>) {
    let items = parse();
    let mut elapsed = Vec::with_capacity(samples);
    for i in 0..20 + samples {
        let start = Instant::now();
        let mut total = 0;
        for _ in 0..batch {
            total += parse();
        }
        let duration = start.elapsed();
        assert_eq!(total, batch * items);
        if i >= 20 {
            elapsed.push(duration.as_secs_f64() * 1e6 / batch as f64);
        }
    }
    (items, elapsed)
}

fn parse_oxc(arena: &Allocator, source: &str, source_type: SourceType) -> usize {
    let result = OxcParser::new(arena, source, source_type)
        .with_options(ParseOptions {
            parse_regular_expression: true,
            ..ParseOptions::default()
        })
        .parse();
    assert!(result.diagnostics.is_empty(), "{:?}", result.diagnostics);
    black_box(&result.program).body.len()
}

fn main() {
    let args: Vec<_> = env::args().skip(1).collect();
    let [engine, file, batch, samples, goal @ ..] = args.as_slice() else {
        panic!("usage: compare-ts-rust <oxc|oxc-reuse|swc> <file> <batch> <samples> [script]");
    };
    let is_module = match goal {
        [] => true,
        [goal] if goal == "script" => false,
        _ => panic!("invalid source goal"),
    };
    let batch: usize = batch.parse().unwrap();
    let samples: usize = samples.parse().unwrap();
    assert!(batch > 0 && samples > 0);
    let source = fs::read_to_string(file).unwrap();
    let fingerprint = source
        .as_bytes()
        .iter()
        .fold(14695981039346656037u64, |h, b| {
            (h ^ u64::from(*b)).wrapping_mul(1099511628211)
        });
    let (items, elapsed) = match engine.as_str() {
        "oxc" => {
            let source_type = SourceType::from_path(Path::new(file))
                .unwrap()
                .with_module(is_module);
            sample(batch, samples, || {
                parse_oxc(&Allocator::default(), &source, source_type)
            })
        }
        "oxc-reuse" => {
            let source_type = SourceType::from_path(Path::new(file))
                .unwrap()
                .with_module(is_module);
            let mut arena = Allocator::default();
            sample(batch, samples, || {
                let items = parse_oxc(&arena, &source, source_type);
                arena.reset();
                items
            })
        }
        "swc" => {
            let source_map: Lrc<SourceMap> = Default::default();
            let source_file =
                source_map.new_source_file(FileName::Custom(file.clone()).into(), source.clone());
            let syntax = Syntax::Typescript(TsSyntax {
                tsx: file.ends_with(".tsx"),
                dts: file.ends_with(".d.ts"),
                ..TsSyntax::default()
            });
            sample(batch, samples, || {
                let lexer = Lexer::new(
                    syntax,
                    Default::default(),
                    StringInput::from(&*source_file),
                    None,
                );
                let mut parser = SwcParser::new_from(lexer);
                let items = if is_module {
                    black_box(&parser.parse_module().unwrap()).body.len()
                } else {
                    black_box(&parser.parse_script().unwrap()).body.len()
                };
                let errors = parser.take_errors();
                assert!(errors.is_empty(), "{errors:?}");
                items
            })
        }
        _ => panic!("unknown engine: {engine}"),
    };
    println!(
        "{{\"engine\":\"{engine}\",\"bytes\":{},\"input_fnv1a64\":\"{fingerprint}\",\"root_items\":{items},\"batch\":{batch},\"samples_us\":{elapsed:?}}}",
        source.len()
    );
}
