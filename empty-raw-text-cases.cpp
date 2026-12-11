TEST(BaseTextShadowNodeTest, rawTextAfterEmptyRawTextKeepsItsOwnAttributes) {
  auto builder = simpleComponentBuilder();
  auto shadowNode = builder.build(
      Element<ParagraphShadowNode>().children({
          Element<TextShadowNode>()
              .props([]() {
                auto props = std::make_shared<TextProps>();
                props->textAttributes.fontSize = 24;
                return props;
              })
              .children({
                  rawTextElement("5"),
              }),
          rawTextElement(""),
          rawTextElement(" items"),
      }));

  auto baseTextAttributes = TextAttributes::defaultTextAttributes();
  AttributedString output;
  BaseTextShadowNode::Attachments attachments;
  BaseTextShadowNode::buildAttributedString(
      baseTextAttributes, *shadowNode, output, attachments);

  EXPECT_EQ(output.getString(), "5 items");

  const auto& fragments = output.getFragments();
  ASSERT_EQ(fragments.size(), 2);
  EXPECT_EQ(fragments[0].string, "5");
  EXPECT_EQ(fragments[0].textAttributes.fontSize, 24);
  EXPECT_EQ(fragments[1].string, " items");
  EXPECT_EQ(fragments[1].textAttributes.fontSize, baseTextAttributes.fontSize);
  EXPECT_EQ(fragments[1].parentShadowView.tag, shadowNode->getTag());
}

TEST(BaseTextShadowNodeTest, rawTextAfterLeadingEmptyRawTextIsAppended) {
  auto builder = simpleComponentBuilder();
  auto shadowNode = builder.build(
      Element<ParagraphShadowNode>().children({
          rawTextElement(""),
          rawTextElement("x"),
      }));

  auto baseTextAttributes = TextAttributes::defaultTextAttributes();
  AttributedString output;
  BaseTextShadowNode::Attachments attachments;
  BaseTextShadowNode::buildAttributedString(
      baseTextAttributes, *shadowNode, output, attachments);

  ASSERT_EQ(output.getFragments().size(), 1);
  EXPECT_EQ(output.getString(), "x");
}
