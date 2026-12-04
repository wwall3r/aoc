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

Check_Proc :: #type proc(grid: string, grid_size: int) -> int

part1 :: proc(input: string) {
	parse(input, check_grid_part1)
}

part2 :: proc(input: string) {
	parse(input, check_grid_part2)
}

parse :: proc(input: string, check_grid: Check_Proc) {
	// this is a little complex because I put all the samples in one file with
	// their expected value so I could see all their answers at once
	start := time.now()

	lines := strings.split(input, "\n")
	defer delete(lines)

	expected := 0
	grid_size := 0
	grid := strings.builder_make()
	defer strings.builder_destroy(&grid)

	for &line in lines {
		if strings.starts_with(line, "#") || strings.starts_with(line, ".") {
			// fmt.println("parse grid")
			line = strings.trim_space(line)
			strings.write_string(&grid, line[:])
			grid_size = len(line)
		} else if len(line) == 0 {
			// fmt.println("empty line")
			// empty line so solve any grid and clear
			if strings.builder_len(grid) > 0 {
				answer := check_grid(strings.to_string(grid), grid_size)
				fmt.println(answer, " = ", expected)
				fmt.println()
			}

			strings.builder_reset(&grid)
		} else {
			expected, _ = strconv.parse_int(strings.trim_space(line), 10)
			// fmt.println("expected", expected)
		}
	}

	// solve
	runtime := time.since(start)
	log.info("Solved in", runtime)
}

print_grid :: proc(grid: string, grid_size: int) {
	fmt.println()

	for y in 0 ..< grid_size {
		fmt.println(strings.substring(grid, y * grid_size, (y + 1) * grid_size))
	}

	fmt.println()
}

is_tree :: proc(runes: []rune, grid_size: int, p: [2]int) -> bool {
	return(
		p.y >= 0 &&
		p.y < grid_size &&
		p.x >= 0 &&
		p.x < grid_size &&
		runes[p.y * grid_size + p.x] == '#' \
	)
}

get_next_tree :: proc(runes: []rune, grid_size: int, p: ^[2]int) -> ([2]int, bool) {
	for i in p.y * grid_size + p.x + 1 ..< grid_size * grid_size {
		if runes[i] == '#' {
			p^ = {i %% grid_size, i / grid_size}
			return p^, true
		}
	}

	return {-1, -1}, false
}

check_grid_part1 :: proc(grid: string, grid_size: int) -> int {
	// print_grid(grid, grid_size)
	runes := utf8.string_to_runes(grid)
	defer delete(runes)

	square_count := 0
	check_tree: [2]int
	delta: [2]int

	cursor := [2]int{-1, 0}

	for tree in get_next_tree(runes, grid_size, &cursor) {
		inner_cursor := [2]int{-1, 0}

		for side in 1 ..< grid_size {
			delta = {side, 0}
			check_tree = tree + delta
			if !is_tree(runes, grid_size, check_tree) do continue

			delta = {-delta.y, delta.x}
			check_tree += delta
			if !is_tree(runes, grid_size, check_tree) do continue

			delta = {-delta.y, delta.x}
			check_tree += delta
			if !is_tree(runes, grid_size, check_tree) do continue

			square_count += 1
		}
	}

	return square_count
}

check_grid_part2 :: proc(grid: string, grid_size: int) -> int {
	// print_grid(grid, grid_size)
	runes := utf8.string_to_runes(grid)
	defer delete(runes)

	square_count := 0
	check_tree: [2]int
	delta: [2]int

	outer_cursor := [2]int{-1, 0}

	for tree in get_next_tree(runes, grid_size, &outer_cursor) {
		inner_cursor := [2]int{-1, 0}

		for next_tree in get_next_tree(runes, grid_size, &inner_cursor) {
			if tree == next_tree do continue

			delta = next_tree - tree

			// see if rotating delta twice more are both trees
			delta = {-delta.y, delta.x}
			check_tree = next_tree + delta
			if !is_tree(runes, grid_size, check_tree) do continue

			delta = {-delta.y, delta.x}
			check_tree += delta
			if !is_tree(runes, grid_size, check_tree) do continue

			square_count += 1
		}
	}

	return square_count / 4
}
