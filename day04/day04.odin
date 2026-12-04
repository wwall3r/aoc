package main

import "core:fmt"
import "core:log"
import "core:mem"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:time"
import "core:unicode/utf8"

Error :: enum u8 {
	ArgsError         = 1,
	FileNotFoundError = 2,
	PartArgError      = 3,
}


main :: proc() {
	exit_code := 0
	defer os.exit(exit_code)

	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				fmt.eprintfln("=== %v allocations not freed: ===", len(track.allocation_map))
				for _, entry in track.allocation_map {
					fmt.eprintfln("- %v bytes @ %v", entry.size, entry.location)
				}
			}

			mem.tracking_allocator_destroy(&track)
		}
	}

	logger := log.create_console_logger()
	defer log.destroy_console_logger(logger)
	context.logger = logger

	err := run()

	exit_code = 0 if err == nil else int(err)

	messages := [Error]string {
		.ArgsError         = "must provide part and input, e.g.: odin run . -- 1 input",
		.PartArgError      = "Part should be either 1, 2, or 0 for both",
		.FileNotFoundError = "Failed to load file",
	}

	if err != nil {
		log.errorf("%v: %s", err, messages[err])
	}
}


run :: proc() -> (err: Error) {
	if len(os.args) < 3 {
		return .ArgsError
	}

	part, ok := strconv.parse_int(os.args[1], 10)
	if !ok || part < 0 || part > 2 {
		return .PartArgError
	}

	file := os.args[2]

	log.debug("part:", part, "file:", file)

	data, read_err := os.read_entire_file(file, context.allocator)
	if read_err != nil {
		return .FileNotFoundError
	}
	defer delete(data)

	input := string(data)

	if part == 0 || part == 1 {
		part1(input)
	}

	if part == 0 || part == 2 {
		part2(input)
	}

	return nil
}

part1 :: proc(input: string) {
	start := time.now()
	lines := strings.split(input, "\n")
	defer delete(lines)

	count := 0
	min := 0

	for &line in lines {
		line = strings.trim_space(line)
		if len(line) < 1 do continue

		barcode := utf8.string_to_runes(line)
		defer delete(barcode)

		min = get_min_instructions(barcode)
		count += min
	}

	runtime := time.since(start)
	log.info("Solved in", runtime, count)
}

get_min_instructions :: proc(barcode: []rune) -> int {
	len_barcode := len(barcode)
	idx := 0

	// Start at instruction length 1. For each non-? rune, see if it will slot
	// into this instruction length (either a free slot or a slot with the same
	// rune).
	//
	// If it collides with another rune, then it fails and we increase the
	// instruction length and try again.
	for l in 1 ..= len(barcode) {
		instructions := make([dynamic]rune, l, l)
		defer delete(instructions)

		failed := false

		for rune, i in barcode {
			if rune == '?' do continue
			idx = i %% l

			// making a new array happens to default to 0 as the value
			if instructions[idx] == 0 || instructions[idx] == rune {
				instructions[idx] = rune
			} else {
				failed = true
				break
			}
		}

		if failed do continue

		return l
	}

	return 0
}

part2 :: proc(input: string) {
	start := time.now()

	line, _ := strings.replace_all(input, "\n", "")
	defer delete(line)

	line = strings.trim_space(line)

	barcode := utf8.string_to_runes(line)
	defer delete(barcode)

	count := get_min_instructions(barcode)

	runtime := time.since(start)
	log.info("Solved in", runtime, count)
}
